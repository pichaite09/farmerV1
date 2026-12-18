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
