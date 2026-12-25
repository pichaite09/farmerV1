from decimal import Decimal
import io
import uuid

PASSWORD = 'Phase3-strong-password-42'
JPEG = b'\xff\xd8\xff\xe0phase3'


def register(client, email):
    response = client.post('/api/v1/auth/register', json={'email': email, 'password': PASSWORD})
    assert response.status_code == 201, response.text
    return {'Authorization': 'Bearer ' + response.json()['access_token']}


def make_plot(client, headers, name='Plot', area=2, plot_id=None):
    body = {'name': name, 'area': area, 'soil': 'loam'}
    if plot_id:
        body['id'] = plot_id
    response = client.post('/api/v1/plots', headers=headers, json=body)
    assert response.status_code == 201, response.text
    return response.json()


def make_cycle(client, headers, plot_id, **overrides):
    body = {
        'name': 'Rice', 'plotId': plot_id, 'cropType': 'rice', 'variety': 'local',
        'plantingMethod': 'direct', 'startDate': '2026-09-01', 'status': 'active',
    }
    body.update(overrides)
    response = client.post('/api/v1/cycles', headers=headers, json=body)
    assert response.status_code == 201, response.text
    return response.json()


def make_vehicle(client, headers):
    response = client.post('/api/v1/vehicles', headers=headers, json={
        'name': 'Tractor', 'category': 'tractor', 'licensePlate': 'ABC 123', 'color': 'orange',
    })
    assert response.status_code == 201, response.text
    return response.json()


def upload(client, headers, parent_type, parent_id, data=JPEG, filename='receipt.jpg'):
    return client.post('/api/v1/attachments', headers=headers, data={
        'parentType': parent_type, 'parentId': parent_id,
    }, files={'file': (filename, io.BytesIO(data), 'image/jpeg')})


def test_cycle_phase3_fields_report_metrics_and_csv_export(client):
    owner = register(client, 'phase3-cycle-owner@example.com')
    other = register(client, 'phase3-cycle-other@example.com')
    plot = make_plot(client, owner, 'North', 2)
    cycle = make_cycle(
        client, owner, plot['id'], yieldAmount='500', yieldUnit='กก.',
        targetHarvestDate='2027-01-15', budgetAmount='12000',
    )
    assert float(cycle['yieldAmount']) == 500
    assert cycle['yieldUnit'] == 'กก.'
    assert cycle['targetHarvestDate'] == '2027-01-15'
    assert float(cycle['budgetAmount']) == 12000

    patched = client.patch('/api/v1/cycles/' + cycle['id'], headers=owner, json={
        'yieldAmount': '800', 'yieldUnit': 'ตัน', 'budgetAmount': '15000',
        'targetHarvestDate': '2027-02-01',
    })
    assert patched.status_code == 200, patched.text
    assert float(patched.json()['yieldAmount']) == 800
    assert patched.json()['yieldUnit'] == 'ตัน'
    assert patched.json()['targetHarvestDate'] == '2027-02-01'
    assert float(patched.json()['budgetAmount']) == 15000

    for kind, category, item, amount in (
        ('income', 'sales', 'ข้าวเปลือก', '10000'),
        ('expense', 'labor', 'ค่าแรง', '4000'),
    ):
        response = client.post('/api/v1/transactions', headers=owner, json={
            'type': kind, 'category': category, 'item': item, 'amount': amount,
            'date': '2026-09-10', 'cycleId': cycle['id'],
        })
        assert response.status_code == 201, response.text

    response = client.get('/api/v1/reports/production-cycles/summary', headers=owner)
    assert response.status_code == 200, response.text
    summary = {x['cycleId']: x for x in response.json()}[cycle['id']]
    assert float(summary['income']) == 10000
    assert float(summary['expense']) == 4000
    assert float(summary['profit']) == 6000
    assert float(summary['plotArea']) == 2
    assert float(summary['costPerRai']) == 2000
    assert float(summary['incomePerRai']) == 5000
    assert float(summary['profitPerRai']) == 3000
    assert float(summary['costPerUnit']) == 5
    assert float(summary['yieldAmount']) == 800
    assert summary['yieldUnit'] == 'ตัน'
    assert summary['targetHarvestDate'] == '2027-02-01'

    exported = client.get('/api/v1/reports/production-cycles/' + cycle['id'] + '/export', headers=owner)
    assert exported.status_code == 200, exported.text
    assert exported.headers['content-type'].startswith('text/csv')
    assert 'attachment;' in exported.headers['content-disposition']
    text = exported.content.decode('utf-8-sig')
    assert 'ข้อมูลรอบการผลิต' in text
    assert 'ข้าวเปลือก' in text
    assert 'ค่าแรง' in text
    assert 'ต้นทุนต่อไร่' in text

    foreign = client.get('/api/v1/reports/production-cycles/' + cycle['id'] + '/export', headers=other)
    assert foreign.status_code == 404


def test_fuel_liters_price_km_per_liter_and_finance_includes_fuel(client):
    owner = register(client, 'phase3-fuel@example.com')
    vehicle = make_vehicle(client, owner)
    records = [
        ('2026-12-01', '1000', '20', '35', '700'),
        ('2026-12-10', '1500', '30', '36', '1080'),
    ]
    created = []
    for day, odo, liters, price, amount in records:
        response = client.post('/api/v1/fuel-records', headers=owner, json={
            'vehicleId': vehicle['id'], 'date': day, 'fuelType': 'ดีเซล',
            'amount': amount, 'odometer': odo, 'liters': liters, 'pricePerLiter': price,
        })
        assert response.status_code == 201, response.text
        body = response.json()
        assert float(body['liters']) == float(liters)
        assert float(body['pricePerLiter']) == float(price)
        created.append(body)

    patched = client.patch('/api/v1/fuel-records/' + created[0]['id'], headers=owner, json={'liters': '22'})
    assert patched.status_code == 200, patched.text
    assert float(patched.json()['liters']) == 22

    report = client.get('/api/v1/reports/fuel', headers=owner)
    assert report.status_code == 200, report.text
    data = report.json()
    assert float(data['totalLiters']) == 52
    assert float(data['totalDistanceKm']) == 500
    assert float(data['averageKmPerLiter']) == round(500 / 52, 2)
    vehicle_row = data['byVehicle'][0]
    assert float(vehicle_row['liters']) == 52
    assert float(vehicle_row['kmPerLiter']) == round(500 / 52, 2)

    response = client.post('/api/v1/transactions', headers=owner, json={
        'type': 'income', 'category': 'sales', 'item': 'ข้าว', 'amount': '5000',
        'date': '2026-12-12',
    })
    assert response.status_code == 201, response.text
    finance = client.get('/api/v1/reports/finance', headers=owner)
    assert finance.status_code == 200, finance.text
    f = finance.json()
    assert float(f['income']) == 5000
    assert float(f['expense']) == 1780
    assert float(f['profit']) == 3220
    fuel_cat = [x for x in f['byCategory'] if x['category'] == 'น้ำมันเชื้อเพลิง']
    assert len(fuel_cat) == 1 and float(fuel_cat[0]['amount']) == 1780
    # No income category is mixed into the expense breakdown.
    assert all(x['category'] != 'sales' for x in f['byCategory'])


def test_offline_client_ids_are_idempotent_and_transaction_attachments_supported(client, tmp_path, monkeypatch):
    from app.database import settings
    monkeypatch.setattr(settings, 'attachment_storage_path', str(tmp_path))
    owner = register(client, 'phase3-offline-owner@example.com')
    other = register(client, 'phase3-offline-other@example.com')

    plot_id = str(uuid.uuid4())
    plot = make_plot(client, owner, 'Field', 1, plot_id=plot_id)
    assert plot['id'] == plot_id

    cycle = make_cycle(client, owner, plot_id)
    activity_id = str(uuid.uuid4())
    activity_body = {
        'id': activity_id, 'cycleId': cycle['id'], 'type': 'fertilize',
        'description': 'ปุ๋ย', 'date': '2026-09-05',
    }
    first_activity = client.post('/api/v1/activities', headers=owner, json=activity_body)
    assert first_activity.status_code == 201, first_activity.text
    assert first_activity.json()['id'] == activity_id
    replay_activity = client.post('/api/v1/activities', headers=owner, json=activity_body)
    assert replay_activity.status_code == 201, replay_activity.text
    assert replay_activity.json()['id'] == activity_id
    listed = client.get('/api/v1/activities', headers=owner).json()
    assert len([x for x in listed if x['id'] == activity_id]) == 1

    tx_id = str(uuid.uuid4())
    tx_body = {
        'id': tx_id, 'type': 'expense', 'category': 'labor', 'item': 'ค่าแรง',
        'amount': '250', 'date': '2026-09-06', 'cycleId': cycle['id'],
    }
    first_tx = client.post('/api/v1/transactions', headers=owner, json=tx_body)
    assert first_tx.status_code == 201, first_tx.text
    assert first_tx.json()['id'] == tx_id
    replay_tx = client.post('/api/v1/transactions', headers=owner, json=tx_body)
    assert replay_tx.status_code == 201, replay_tx.text
    assert replay_tx.json()['id'] == tx_id

    conflict = client.post('/api/v1/plots', headers=other, json={'id': plot_id, 'name': 'Stolen', 'area': 1, 'soil': 'loam'})
    assert conflict.status_code == 409

    receipt = upload(client, owner, 'transaction', tx_id)
    assert receipt.status_code == 201, receipt.text
    assert receipt.json()['parentType'] == 'transaction'
    assert receipt.json()['parentId'] == tx_id
    second = upload(client, owner, 'transaction', tx_id, filename='receipt-2.jpg')
    assert second.status_code == 201, second.text
    attachments = client.get('/api/v1/attachments', headers=owner, params={
        'parentType': 'transaction', 'parentId': tx_id,
    })
    assert attachments.status_code == 200, attachments.text
    assert len(attachments.json()) == 2
    foreign_upload = upload(client, other, 'transaction', tx_id)
    assert foreign_upload.status_code in (403, 404)


def test_vehicle_fuel_type_defaults_patch_and_output(client):
    owner = register(client, 'vehicle-fuel@example.com')
    other = register(client, 'vehicle-fuel-other@example.com')
    created = client.post('/api/v1/vehicles', headers=owner, json={
        'name': 'รถไถ Kubota', 'category': 'รถไถนั่งขับ',
    })
    assert created.status_code == 201, created.text
    assert created.json()['fuelType'] == 'ดีเซล'
    vehicle_id = created.json()['id']

    updated = client.patch('/api/v1/vehicles/' + vehicle_id, headers=owner, json={
        'fuelType': 'เบนซิน',
    })
    assert updated.status_code == 200, updated.text
    assert updated.json()['fuelType'] == 'เบนซิน'

    explicit = client.post('/api/v1/vehicles', headers=owner, json={
        'name': 'รถกระบะ', 'category': 'รถยนต์', 'fuelType': 'ไบโอดีเซล B20',
    })
    assert explicit.status_code == 201, explicit.text
    assert explicit.json()['fuelType'] == 'ไบโอดีเซล B20'

    listed = client.get('/api/v1/vehicles', headers=owner)
    assert listed.status_code == 200
    assert {x['name']: x['fuelType'] for x in listed.json()} == {
        'รถไถ Kubota': 'เบนซิน', 'รถกระบะ': 'ไบโอดีเซล B20',
    }
    assert client.patch('/api/v1/vehicles/' + vehicle_id, headers=other, json={
        'fuelType': 'ดีเซล',
    }).status_code == 404
    assert client.patch('/api/v1/vehicles/' + vehicle_id, headers=owner, json={
        'fuelType': '   ',
    }).status_code == 422


def test_drone_task_creates_income_on_completion_and_reverts(client):
    owner = register(client, 'drone-owner@example.com')
    other = register(client, 'drone-other@example.com')
    plot = make_plot(client, owner, 'North', 2)
    cycle = make_cycle(client, owner, plot['id'])

    bad_kind = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'Drone', 'cycleId': cycle['id'], 'dueDate': '2026-12-20', 'kind': 'plane',
    })
    assert bad_kind.status_code == 422
    bad_area = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'Drone', 'cycleId': cycle['id'], 'dueDate': '2026-12-20',
        'kind': 'drone', 'areaRai': 0, 'amount': 3500,
    })
    assert bad_area.status_code == 422
    bad_amount = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'Drone', 'cycleId': cycle['id'], 'dueDate': '2026-12-20',
        'kind': 'drone', 'areaRai': 5, 'amount': -1,
    })
    assert bad_amount.status_code == 422

    created = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'บินโดรนแปลงนา 3', 'dueDate': '2026-12-20',
        'status': 'pending', 'kind': 'drone', 'areaRai': 12.5, 'amount': 3500,
    })
    assert created.status_code == 201, created.text
    task = created.json()
    assert task['kind'] == 'drone'
    assert task['cycleId'] is None
    assert float(task['areaRai']) == 12.5
    assert float(task['amount']) == 3500
    assert task['incomeTransactionId'] is None

    forced_no_cycle = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'บินโดรนไม่ผูก', 'cycleId': cycle['id'], 'dueDate': '2026-12-22',
        'status': 'pending', 'kind': 'drone', 'areaRai': 3, 'amount': 900,
    })
    assert forced_no_cycle.status_code == 201, forced_no_cycle.text
    assert forced_no_cycle.json()['cycleId'] is None
    assert client.delete('/api/v1/tasks/' + forced_no_cycle.json()['id'], headers=owner).status_code == 204
    regular_without_cycle = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'งานปกติไม่มีรอบ', 'dueDate': '2026-12-20', 'status': 'pending',
    })
    assert regular_without_cycle.status_code == 422
    task_id = task['id']
    assert client.get('/api/v1/transactions', headers=owner).json() == []

    assert client.patch('/api/v1/tasks/' + task_id, headers=other, json={'status': 'completed'}).status_code == 404
    in_progress = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'in_progress'})
    assert in_progress.status_code == 200, in_progress.text
    assert in_progress.json()['incomeTransactionId'] is None
    assert client.get('/api/v1/transactions', headers=owner).json() == []

    completed = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'completed'})
    assert completed.status_code == 200, completed.text
    tx_id = completed.json()['incomeTransactionId']
    assert tx_id
    txs = client.get('/api/v1/transactions', headers=owner).json()
    assert len(txs) == 1
    tx = txs[0]
    assert tx['id'] == tx_id
    assert tx['type'] == 'income'
    assert tx['category'] == 'บินโดรน'
    assert tx['item'] == 'บินโดรนแปลงนา 3'
    assert float(tx['amount']) == 3500
    assert tx['date'] == '2026-12-20'
    assert tx['cycleId'] is None

    edited = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={
        'name': 'บินโดรนแปลงนา 4', 'amount': 4200, 'dueDate': '2026-12-21',
    })
    assert edited.status_code == 200, edited.text
    assert edited.json()['incomeTransactionId'] == tx_id
    txs = client.get('/api/v1/transactions', headers=owner).json()
    assert len(txs) == 1
    assert txs[0]['item'] == 'บินโดรนแปลงนา 4'
    assert float(txs[0]['amount']) == 4200
    assert txs[0]['date'] == '2026-12-21'

    reverted = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'pending'})
    assert reverted.status_code == 200, reverted.text
    assert reverted.json()['incomeTransactionId'] is None
    assert client.get('/api/v1/transactions', headers=owner).json() == []

    completed2 = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'completed'})
    assert completed2.status_code == 200, completed2.text
    tx_id2 = completed2.json()['incomeTransactionId']
    assert tx_id2 and tx_id2 != tx_id
    again = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'completed'})
    assert again.status_code == 200
    assert again.json()['incomeTransactionId'] == tx_id2
    assert len(client.get('/api/v1/transactions', headers=owner).json()) == 1

    normal = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'งานปกติ', 'cycleId': cycle['id'], 'dueDate': '2026-12-20', 'status': 'pending',
    })
    assert normal.status_code == 201
    assert normal.json()['kind'] == 'general'
    assert normal.json()['incomeTransactionId'] is None
    client.patch('/api/v1/tasks/' + normal.json()['id'], headers=owner, json={'status': 'completed'})
    txs = client.get('/api/v1/transactions', headers=owner).json()
    assert len(txs) == 1
    assert txs[0]['id'] == tx_id2


def test_completed_task_auto_creates_and_syncs_activity_except_drone(client):
    from datetime import date
    owner = register(client, 'auto-activity-owner@example.com')
    plot = make_plot(client, owner, 'North', 2)
    cycle = make_cycle(client, owner, plot['id'])

    created = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'ใส่ปุ๋ย', 'cycleId': cycle['id'], 'dueDate': '2026-12-20',
        'status': 'pending', 'description': 'รอบแรก',
    })
    assert created.status_code == 201, created.text
    task_id = created.json()['id']
    assert client.get('/api/v1/activities', headers=owner).json() == []

    completed = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'completed'})
    assert completed.status_code == 200, completed.text
    acts = client.get('/api/v1/activities', headers=owner).json()
    assert len(acts) == 1
    auto = acts[0]
    assert auto['type'] == 'ใส่ปุ๋ย'
    assert auto['description'] == 'รอบแรก'
    assert auto['cycleId'] == cycle['id']
    assert auto['taskId'] == task_id
    assert auto['date'] == date.today().isoformat()

    again = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'completed'})
    assert again.status_code == 200
    assert len(client.get('/api/v1/activities', headers=owner).json()) == 1

    edited = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={
        'name': 'ใส่ปุ๋ยครั้งที่ 2', 'description': 'ปรับปรุง',
    })
    assert edited.status_code == 200, edited.text
    acts = client.get('/api/v1/activities', headers=owner).json()
    assert len(acts) == 1
    assert acts[0]['id'] == auto['id']
    assert acts[0]['type'] == 'ใส่ปุ๋ยครั้งที่ 2'
    assert acts[0]['description'] == 'ปรับปรุง'

    reverted = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'pending'})
    assert reverted.status_code == 200
    assert client.get('/api/v1/activities', headers=owner).json() == []

    completed2 = client.patch('/api/v1/tasks/' + task_id, headers=owner, json={'status': 'completed'})
    assert completed2.status_code == 200
    acts2 = client.get('/api/v1/activities', headers=owner).json()
    assert len(acts2) == 1
    assert acts2[0]['taskId'] == task_id
    assert acts2[0]['id'] != auto['id']

    drone = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'บินโดรนไม่สร้างกิจกรรม', 'dueDate': '2026-12-20',
        'status': 'pending', 'kind': 'drone', 'areaRai': 5, 'amount': 1000,
    })
    assert drone.status_code == 201, drone.text
    drone_done = client.patch('/api/v1/tasks/' + drone.json()['id'], headers=owner, json={'status': 'completed'})
    assert drone_done.status_code == 200
    acts3 = client.get('/api/v1/activities', headers=owner).json()
    assert len(acts3) == 1
    assert all(a['taskId'] != drone.json()['id'] for a in acts3)
    assert acts3[0]['taskId'] == task_id

def test_task_and_recent_activity_include_attachment_image_metadata(client):
    owner = register(client, 'phase3-task-image@example.com')
    plot = make_plot(client, owner, 'Figure Plot', 2)
    cycle = make_cycle(client, owner, plot['id'])
    created = client.post('/api/v1/tasks', headers=owner, json={
        'name': ' photograph task', 'cycleId': cycle['id'],
        'dueDate': '2026-12-20', 'status': 'pending',
    })
    assert created.status_code == 201, created.text
    task = created.json()
    first = upload(client, owner, 'task', task['id'])
    assert first.status_code == 201, first.text
    second = upload(client, owner, 'task', task['id'], filename='second.jpg')
    assert second.status_code == 201, second.text

    tasks = client.get('/api/v1/tasks', headers=owner)
    assert tasks.status_code == 200, tasks.text
    saved = next(t for t in tasks.json() if t['id'] == task['id'])
    assert saved['imageCount'] == 2
    assert saved['imageUrl'].startswith('/api/v1/attachments/')
    assert saved['imageUrl'].endswith('/content')

    completed = client.patch('/api/v1/tasks/' + task['id'], headers=owner, json={'status': 'completed'})
    assert completed.status_code == 200, completed.text
    dashboard = client.get('/api/v1/dashboard', headers=owner)
    assert dashboard.status_code == 200, dashboard.text
    activity = next(
        a for a in dashboard.json()['recentActivities']
        if a.get('taskId') == task['id']
    )
    assert activity['imageCount'] == 2
    assert activity['imageUrl'].startswith('/api/v1/attachments/')
    assert activity['imageUrl'].endswith('/content')

def test_drone_completion_recent_transaction_links_source_task_for_feed_photo(client):
    owner = register(client, 'phase3-drone-feed-photo@example.com')
    created = client.post('/api/v1/tasks', headers=owner, json={
        'name': 'บินโดรนทดสอบรูป', 'dueDate': '2026-12-21', 'status': 'pending',
        'kind': 'drone', 'areaRai': 5, 'amount': 2000,
    })
    assert created.status_code == 201, created.text
    task = created.json()
    shot = upload(client, owner, 'task', task['id'])
    assert shot.status_code == 201, shot.text
    done = client.patch('/api/v1/tasks/' + task['id'], headers=owner, json={'status': 'completed'})
    assert done.status_code == 200, done.text
    dashboard = client.get('/api/v1/dashboard', headers=owner)
    assert dashboard.status_code == 200, dashboard.text
    payload = dashboard.json()
    tx = next(x for x in payload['recentTransactions'] if x.get('sourceTaskId') == task['id'])
    assert tx['type'] == 'income'
    assert tx['category'] == 'บินโดรน'
    assert Decimal(str(tx['amount'])) == Decimal('2000')
    assert not any(a.get('taskId') == task['id'] for a in payload['recentActivities'])
    tx_row = next(x for x in client.get('/api/v1/transactions', headers=owner).json() if x['id'] == tx['id'])
    assert tx_row['sourceTaskId'] == task['id']
    assert tx_row['imageCount'] == 1
    assert tx_row['imageUrl'].startswith('/api/v1/attachments/')
    assert tx_row['imageUrl'].endswith('/content')

def test_income_transaction_exposes_multiple_receipt_photos(client):
    owner = register(client, 'phase3-income-photos@example.com')
    created = client.post('/api/v1/transactions', headers=owner, json={
        'type': 'income', 'category': 'ขายข้าวเปลือก', 'item': 'ขายข้าว 50 กระสอบ',
        'amount': 18000, 'date': '2026-12-20',
    })
    assert created.status_code == 201, created.text
    tx = created.json()
    first = upload(client, owner, 'transaction', tx['id'])
    second = upload(client, owner, 'transaction', tx['id'], filename='slip2.jpg')
    assert first.status_code == 201, first.text
    assert second.status_code == 201, second.text
    listed = client.get('/api/v1/transactions', headers=owner)
    assert listed.status_code == 200, listed.text
    row = next(x for x in listed.json() if x['id'] == tx['id'])
    assert row['imageCount'] == 2
    assert row['imageUrl'].startswith('/api/v1/attachments/')
    assert row['imageUrl'].endswith('/content')
    assert row['sourceTaskId'] is None

