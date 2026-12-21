import csv
import io
from datetime import date, datetime, timezone
from decimal import Decimal
from fastapi import APIRouter, Depends, Query, HTTPException, Response
from sqlalchemy import select, func, desc
from sqlalchemy.orm import Session
from uuid import UUID
from app.database import get_db
from app.main import farmer_session
from app.models import Transaction, FuelRecord, Vehicle, Plot, ProductionCycle, Activity, Task, FieldInspection, Attachment
from app.phase3 import DEFAULTS, user
router=APIRouter(prefix='/api/v1')
def bounds(frm,to):
    if frm and to and frm>to: raise HTTPException(422,'from must not exceed to')

@router.get('/dashboard')
def dashboard(frm:date|None=Query(None,alias='from'),to:date|None=Query(None),identity=Depends(farmer_session),db:Session=Depends(get_db)):
    bounds(frm,to)
    owner_id=user(identity).id
    today=date.today()
    if frm is None: frm=today.replace(day=1)
    if to is None: to=today
    plots_q=select(Plot).where(Plot.owner_id==owner_id)
    cycles_q=select(ProductionCycle).where(ProductionCycle.owner_id==owner_id, ProductionCycle.status=='active')
    plots=db.scalars(plots_q).all(); active=db.scalars(cycles_q).all()
    cycles_by_id={x.id:x for x in db.scalars(select(ProductionCycle).where(ProductionCycle.owner_id==owner_id)).all()}
    plots_by_id={x.id:x.name for x in plots}
    vehicles_by_id={x.id:x.name for x in db.scalars(select(Vehicle).where(Vehicle.owner_id==owner_id)).all()}
    def plot_name(cycle_id):
        cycle=cycles_by_id.get(cycle_id)
        return plots_by_id.get(cycle.plot_id) if cycle else None
    tx=db.scalars(select(Transaction).where(Transaction.owner_id==owner_id,Transaction.date>=frm,Transaction.date<=to)).all()
    fuel_all=db.scalars(select(FuelRecord).where(FuelRecord.owner_id==owner_id,FuelRecord.date>=frm,FuelRecord.date<=to).order_by(FuelRecord.date.desc(),FuelRecord.created_at.desc())).all()
    fuel_rows=fuel_all[:10]
    fuel_spend_rows=db.scalars(select(FuelRecord).where(FuelRecord.owner_id==owner_id,FuelRecord.date>=frm,FuelRecord.date<=to,FuelRecord.transaction_id.is_(None))).all()
    activities=db.scalars(select(Activity).where(Activity.owner_id==owner_id).order_by(Activity.date.desc(),Activity.created_at.desc()).limit(5)).all()
    recent_tx=db.scalars(select(Transaction).where(Transaction.owner_id==owner_id).order_by(Transaction.date.desc(),Transaction.created_at.desc()).limit(5)).all()
    recent_tasks=db.scalars(select(Task).where(Task.owner_id==owner_id).order_by(Task.due_date.desc(),Task.created_at.desc()).limit(5)).all()
    recent_inspections=db.scalars(select(FieldInspection).where(FieldInspection.owner_id==owner_id,FieldInspection.overall_status=='good').order_by(FieldInspection.inspection_date.desc(),FieldInspection.created_at.desc()).limit(5)).all()
    income=sum((x.amount for x in tx if x.type=='income'),Decimal('0')); expense=sum((x.amount for x in tx if x.type=='expense'),Decimal('0'))
    fuel_spend=sum((x.amount for x in fuel_spend_rows),Decimal('0'))
    expense += fuel_spend
    year_start=date(today.year,1,1)
    ytx=db.scalars(select(Transaction).where(Transaction.owner_id==owner_id,Transaction.date>=year_start,Transaction.date<=today)).all()
    yfuel_spend=sum((x.amount for x in db.scalars(select(FuelRecord).where(FuelRecord.owner_id==owner_id,FuelRecord.date>=year_start,FuelRecord.date<=today,FuelRecord.transaction_id.is_(None))).all()),Decimal('0'))
    year_income=sum((x.amount for x in ytx if x.type=='income'),Decimal('0'))
    year_expense=sum((x.amount for x in ytx if x.type=='expense'),Decimal('0'))+yfuel_spend
    year_profit=year_income-year_expense
    fuel_by_vehicle={}
    for r in fuel_all:
        g=fuel_by_vehicle.setdefault(r.vehicle_id,{'vehicleId':r.vehicle_id,'vehicleName':vehicles_by_id.get(r.vehicle_id,'ไม่พบยานพาหนะ'),'amount':Decimal('0'),'liters':Decimal('0'),'count':0,'records':[]})
        g['amount']+=r.amount
        g['liters']+=(r.liters or Decimal('0'))
        g['count']+=1
        g['records'].append({'id':r.id,'date':r.date,'fuelType':r.fuel_type,'amount':r.amount,'liters':r.liters,'pricePerLiter':r.price_per_liter,'odometer':r.odometer,'details':r.details})
    fuel_by_vehicle_list=sorted(fuel_by_vehicle.values(),key=lambda x: x['amount'],reverse=True)
    last_odo={}
    for r in db.scalars(select(FuelRecord).where(FuelRecord.owner_id==owner_id,FuelRecord.odometer.is_not(None)).order_by(FuelRecord.date.desc(),FuelRecord.created_at.desc())).all():
        if r.vehicle_id not in last_odo:
            last_odo[r.vehicle_id]={'vehicleId':r.vehicle_id,'odometer':r.odometer,'date':r.date}
    fuel_last_odometer=list(last_odo.values())
    bycat={}
    for x in tx:
        if x.type=='expense': bycat[x.category]=bycat.get(x.category,Decimal('0'))+x.amount
    if fuel_spend: bycat['น้ำมันเชื้อเพลิง']=bycat.get('น้ำมันเชื้อเพลิง',Decimal('0'))+fuel_spend
    def _activity_image(a):
        if a.image_url:
            return a.image_url, 0
        if a.task_id:
            rows = db.scalars(select(Attachment).where(
                Attachment.parent_type == 'task',
                Attachment.parent_id == a.task_id,
            ).order_by(desc(Attachment.created_at), desc(Attachment.id))).all()
            if rows:
                return f'/api/v1/attachments/{rows[0].id}/content', len(rows)
        return None, 0
    drone_tx_tasks={x.income_transaction_id:x.id for x in db.scalars(select(Task).where(Task.owner_id==owner_id,Task.kind=='drone',Task.income_transaction_id.is_not(None))).all()}
    activity_rows = []
    for x in activities:
        img_url, img_count = _activity_image(x)
        activity_rows.append({'id':x.id,'cycleId':x.cycle_id,'plotName':plot_name(x.cycle_id),'type':x.type,'description':x.description,'date':x.date,'createdAt':x.created_at,'taskId':x.task_id,'imageUrl':img_url,'imageCount':img_count})
    return {'plots':len(plots),'totalArea':sum((x.area for x in plots),Decimal('0')),'activeCycles':len(active),'income':income,'expense':expense,'profit':income-expense,'fuelSpend':fuel_spend,'fuelByVehicle':fuel_by_vehicle_list,'fuelLastOdometers':fuel_last_odometer,'year':today.year,'yearIncome':year_income,'yearExpense':year_expense,'yearProfit':year_profit,'expenseByCategory':[{'category':k,'amount':v} for k,v in bycat.items()],'recentTasks':[{'id':x.id,'name':x.name,'cycleId':x.cycle_id,'plotName':plot_name(x.cycle_id),'dueDate':x.due_date,'status':x.status,'description':x.description,'createdAt':x.created_at,'kind':x.kind,'areaRai':x.area_rai,'amount':x.amount,'incomeTransactionId':x.income_transaction_id} for x in recent_tasks],'recentInspections':[{'id':x.id,'cycleId':x.cycle_id,'plotName':plot_name(x.cycle_id),'cycleName':cycles_by_id.get(x.cycle_id).name if x.cycle_id in cycles_by_id else None,'inspectionDate':x.inspection_date,'overallStatus':x.overall_status,'notes':x.notes,'createdAt':x.created_at} for x in recent_inspections],'recentActivities':activity_rows,'recentTransactions':[{'id':x.id,'type':x.type,'category':x.category,'item':x.item,'amount':x.amount,'date':x.date,'plotName':plot_name(x.cycle_id),'createdAt':x.created_at,'sourceTaskId':drone_tx_tasks.get(x.id)} for x in recent_tx],'recentFuelRecords':[{'id':x.id,'vehicleId':x.vehicle_id,'vehicleName':vehicles_by_id.get(x.vehicle_id,'ไม่พบยานพาหนะ'),'date':x.date,'fuelType':x.fuel_type,'amount':x.amount,'details':x.details} for x in fuel_rows]}
def _ratio(value, base):
    try:
        b = Decimal(str(base))
        if b <= 0:
            return None
        return float((Decimal(str(value)) / b).quantize(Decimal('0.01')))
    except Exception:
        return None


@router.get('/reports/production-cycles/summary')
def production_cycle_summary(frm:date|None=Query(None,alias='from'),to:date|None=Query(None),identity=Depends(farmer_session),db:Session=Depends(get_db)):
    bounds(frm,to)
    owner_id=user(identity).id
    cycles=db.scalars(select(ProductionCycle).where(ProductionCycle.owner_id==owner_id).order_by(ProductionCycle.start_date.desc(),ProductionCycle.id.desc())).all()
    if not cycles:
        return []

    cycle_ids=[cycle.id for cycle in cycles]
    plot_rows=db.scalars(select(Plot).where(Plot.owner_id==owner_id)).all()
    plots={plot.id:plot.name for plot in plot_rows}
    plot_areas={plot.id:plot.area for plot in plot_rows}

    activities_query=select(Activity).where(Activity.owner_id==owner_id,Activity.cycle_id.in_(cycle_ids))
    if frm is not None:
        activities_query=activities_query.where(Activity.date>=frm)
    if to is not None:
        activities_query=activities_query.where(Activity.date<=to)
    activities_by_cycle={cycle_id:[] for cycle_id in cycle_ids}
    for activity in db.scalars(activities_query.order_by(Activity.date.desc(),Activity.id.desc())).all():
        activities_by_cycle[activity.cycle_id].append({
            'id':activity.id,'type':activity.type,'description':activity.description,
            'date':activity.date,'createdAt':activity.created_at,
        })

    tasks_query=select(Task).where(Task.owner_id==owner_id,Task.cycle_id.in_(cycle_ids))
    if frm is not None:
        tasks_query=tasks_query.where(Task.due_date>=frm)
    if to is not None:
        tasks_query=tasks_query.where(Task.due_date<=to)
    tasks_by_cycle={cycle_id:[] for cycle_id in cycle_ids}
    for task in db.scalars(tasks_query.order_by(Task.due_date,Task.id)).all():
        tasks_by_cycle[task.cycle_id].append({
            'id':task.id,'name':task.name,'dueDate':task.due_date,'status':task.status,
            'description':task.description,'createdAt':task.created_at,
        })

    transactions_query=select(Transaction).where(
        Transaction.owner_id==owner_id,
        Transaction.cycle_id.in_(cycle_ids),
    )
    if frm is not None:
        transactions_query=transactions_query.where(Transaction.date>=frm)
    if to is not None:
        transactions_query=transactions_query.where(Transaction.date<=to)
    totals_by_cycle={cycle_id:{'income':Decimal('0'),'expense':Decimal('0')} for cycle_id in cycle_ids}
    transactions_by_cycle={cycle_id:[] for cycle_id in cycle_ids}
    for transaction in db.scalars(transactions_query.order_by(Transaction.date.desc(),Transaction.id.desc())).all():
        if transaction.type in totals_by_cycle[transaction.cycle_id]:
            totals_by_cycle[transaction.cycle_id][transaction.type] += transaction.amount
        transactions_by_cycle[transaction.cycle_id].append({
            'id':transaction.id,'type':transaction.type,'category':transaction.category,
            'item':transaction.item,'amount':transaction.amount,'date':transaction.date,
            'fuelRecordId':transaction.fuel_record_id,'createdAt':transaction.created_at,
        })

    summaries=[]
    for cycle in cycles:
        tasks=tasks_by_cycle[cycle.id]
        totals=totals_by_cycle[cycle.id]
        income=totals['income']; expense=totals['expense']; profit=income-expense
        area=plot_areas.get(cycle.plot_id)
        summaries.append({
            'cycleId':cycle.id,
            'plotId':cycle.plot_id,
            'plotName':plots.get(cycle.plot_id),
            'plotArea':area,
            'cycleName':cycle.name,
            'startDate':cycle.start_date,
            'endDate':None,
            'status':cycle.status,
            'yieldAmount':cycle.yield_amount,
            'yieldUnit':cycle.yield_unit,
            'targetHarvestDate':cycle.target_harvest_date,
            'budgetAmount':cycle.budget_amount,
            'activities':activities_by_cycle[cycle.id],
            'activityCount':len(activities_by_cycle[cycle.id]),
            'tasks':tasks,
            'taskCount':len(tasks),
            'completedTaskCount':sum(task['status']=='completed' for task in tasks),
            'income':income,
            'expense':expense,
            'profit':profit,
            'costPerRai':_ratio(expense, area),
            'incomePerRai':_ratio(income, area),
            'profitPerRai':_ratio(profit, area),
            'costPerUnit':_ratio(expense, cycle.yield_amount),
            'transactions':transactions_by_cycle[cycle.id],
        })
    return summaries


@router.get('/reports/production-cycles/{cycle_id}/export')
def export_production_cycle(cycle_id: UUID, identity=Depends(farmer_session), db:Session=Depends(get_db)):
    owner_id=user(identity).id
    cycle=db.scalar(select(ProductionCycle).where(ProductionCycle.id==cycle_id, ProductionCycle.owner_id==owner_id))
    if cycle is None:
        raise HTTPException(404, 'Resource not found')
    plot=db.get(Plot, cycle.plot_id)
    activities=db.scalars(select(Activity).where(Activity.owner_id==owner_id, Activity.cycle_id==cycle.id).order_by(Activity.date, Activity.id)).all()
    tasks=db.scalars(select(Task).where(Task.owner_id==owner_id, Task.cycle_id==cycle.id).order_by(Task.due_date, Task.id)).all()
    txs=db.scalars(select(Transaction).where(Transaction.owner_id==owner_id, Transaction.cycle_id==cycle.id).order_by(Transaction.date, Transaction.id)).all()
    inspections=db.scalars(select(FieldInspection).where(FieldInspection.owner_id==owner_id, FieldInspection.cycle_id==cycle.id).order_by(FieldInspection.inspection_date, FieldInspection.id)).all()
    income=sum((x.amount for x in txs if x.type=='income'), Decimal('0'))
    expense=sum((x.amount for x in txs if x.type=='expense'), Decimal('0'))
    profit=income-expense
    area=plot.area if plot else None
    buf=io.StringIO()
    w=csv.writer(buf)
    w.writerow(['ข้อมูลรอบการผลิต'])
    w.writerow(['ชื่อรอบ', cycle.name])
    w.writerow(['แปลง', plot.name if plot else ''])
    w.writerow(['พืช', cycle.crop_type, 'สายพันธุ์', cycle.variety or '', 'วิธีปลูก', cycle.planting_method])
    w.writerow(['วันเริ่ม', cycle.start_date.isoformat(), 'สถานะ', cycle.status])
    w.writerow(['วันเก็บเกี่ยวเป้าหมาย', cycle.target_harvest_date.isoformat() if cycle.target_harvest_date else ''])
    w.writerow(['ผลผลิต', cycle.yield_amount if cycle.yield_amount is not None else '', cycle.yield_unit or ''])
    w.writerow(['งบประมาณ', cycle.budget_amount if cycle.budget_amount is not None else ''])
    w.writerow(['รายรับ', income, 'รายจ่าย', expense, 'กำไร', profit])
    w.writerow(['ต้นทุนต่อไร่', _ratio(expense, area) or '', 'รายได้ต่อไร่', _ratio(income, area) or '', 'กำไรต่อไร่', _ratio(profit, area) or ''])
    w.writerow([])
    w.writerow(['กิจกรรม'])
    w.writerow(['วันที่', 'ประเภท', 'รายละเอียด'])
    for x in activities:
        w.writerow([x.date.isoformat(), x.type, x.description or ''])
    w.writerow([])
    w.writerow(['ตารางงาน'])
    w.writerow(['กำหนด', 'ชื่องาน', 'สถานะ', 'รายละเอียด'])
    for x in tasks:
        w.writerow([x.due_date.isoformat(), x.name, x.status, x.description or ''])
    w.writerow([])
    w.writerow(['รายการเงิน'])
    w.writerow(['วันที่', 'ประเภท', 'หมวดหมู่', 'รายการ', 'จำนวนเงิน'])
    for x in txs:
        w.writerow([x.date.isoformat(), x.type, x.category, x.item, x.amount])
    w.writerow([])
    w.writerow(['ตรวจแปลง'])
    w.writerow(['วันที่ตรวจ', 'สถานะ', 'หมายเหตุ', 'คำแนะนำ'])
    for x in inspections:
        w.writerow([x.inspection_date.isoformat(), x.overall_status, x.notes or '', x.recommendation or ''])
    return Response(
        content='\ufeff' + buf.getvalue(),
        media_type='text/csv; charset=utf-8',
        headers={'Content-Disposition': f'attachment; filename="cycle-{cycle.id}.csv"'},
    )


@router.get('/reports/finance')
def finance(frm:date|None=Query(None,alias='from'),to:date|None=Query(None),cycle_id:UUID|None=None,identity=Depends(farmer_session),db:Session=Depends(get_db)):
    bounds(frm,to)
    owner_id=user(identity).id
    q=select(Transaction).where(Transaction.owner_id==owner_id)
    if frm:q=q.where(Transaction.date>=frm)
    if to:q=q.where(Transaction.date<=to)
    if cycle_id:q=q.where(Transaction.cycle_id==cycle_id)
    rows=db.scalars(q).all()
    fuel_rows=[]
    if cycle_id is None:
        fq=select(FuelRecord).where(FuelRecord.owner_id==owner_id, FuelRecord.transaction_id.is_(None))
        if frm:fq=fq.where(FuelRecord.date>=frm)
        if to:fq=fq.where(FuelRecord.date<=to)
        fuel_rows=db.scalars(fq).all()
    income=sum((x.amount for x in rows if x.type=='income'),Decimal('0'))
    expense=sum((x.amount for x in rows if x.type=='expense'),Decimal('0')) + sum((x.amount for x in fuel_rows),Decimal('0'))
    bycat={};bycycle={}
    for x in rows:
        if x.type!='expense': continue
        bycat[x.category]=bycat.get(x.category,Decimal('0'))+x.amount
        ck=str(x.cycle_id) if x.cycle_id else None
        bycycle[ck]=bycycle.get(ck,Decimal('0'))+x.amount
    if fuel_rows:
        fuel_total=sum((x.amount for x in fuel_rows),Decimal('0'))
        bycat['น้ำมันเชื้อเพลิง']=bycat.get('น้ำมันเชื้อเพลิง',Decimal('0'))+fuel_total
        bycycle[None]=bycycle.get(None,Decimal('0'))+fuel_total
    return {'income':income,'expense':expense,'profit':income-expense,'byCategory':[{'category':k,'amount':v} for k,v in bycat.items()],'byCycle':[{'cycleId':k,'amount':v} for k,v in bycycle.items()]}


@router.get('/reports/fuel')
def fuel(frm:date|None=Query(None,alias='from'),to:date|None=Query(None),vehicle_id:UUID|None=None,identity=Depends(farmer_session),db:Session=Depends(get_db)):
    bounds(frm,to)
    owner_id=user(identity).id
    q=select(FuelRecord).where(FuelRecord.owner_id==owner_id)
    if frm:q=q.where(FuelRecord.date>=frm)
    if to:q=q.where(FuelRecord.date<=to)
    if vehicle_id:q=q.where(FuelRecord.vehicle_id==vehicle_id)
    rows=db.scalars(q).all(); bv={};bt={};by_vehicle_rows={}
    for x in rows:
        bv[str(x.vehicle_id)]=bv.get(str(x.vehicle_id),Decimal('0'))+x.amount
        bt[x.fuel_type]=bt.get(x.fuel_type,Decimal('0'))+x.amount
        by_vehicle_rows.setdefault(x.vehicle_id,[]).append(x)
    total_liters=sum((x.liters for x in rows if x.liters is not None),Decimal('0'))
    total_distance=Decimal('0')
    by_vehicle=[]
    for vid,xs in by_vehicle_rows.items():
        odos=[x.odometer for x in xs if x.odometer is not None]
        distance=(max(odos)-min(odos)) if len(odos)>=2 else Decimal('0')
        liters=sum((x.liters for x in xs if x.liters is not None),Decimal('0'))
        kmpl=(distance/liters) if distance>0 and liters>0 else None
        if distance>0: total_distance+=distance
        by_vehicle.append({
            'vehicleId':str(vid),
            'amount':bv[str(vid)],
            'liters':liters,
            'distanceKm':distance,
            'kmPerLiter':float(kmpl.quantize(Decimal('0.01'))) if kmpl is not None else None,
        })
    avg=(total_distance/total_liters) if total_distance>0 and total_liters>0 else None
    return {
        'totalAmount':sum((x.amount for x in rows),Decimal('0')),
        'totalLiters':total_liters,
        'totalDistanceKm':total_distance,
        'averageKmPerLiter':float(avg.quantize(Decimal('0.01'))) if avg is not None else None,
        'byVehicle':by_vehicle,
        'byFuelType':[{'fuelType':k,'amount':v} for k,v in bt.items()],
    }
