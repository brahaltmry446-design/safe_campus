'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  redactDescription, distanceMetres, eligible, detectDuplicate, geminiMatch,
  createCampusReport, studentReport, updateReportStatus, separateDuplicate,
} = require('../src/services/duplicateReport.service');
const { approvedTask } = require('../src/services/repairRating.service');

const NOW = new Date('2026-12-31T10:00:00Z');
const location = { LocationID: 7, BuildingName: 'كلية الهندسة', FloorLevel: 'الأول', RoomOrDetails: 'مختبر 300' };
const category = { CategoryID: 5, CategoryName: 'تسرب مياه' };
const base = {
  ReportID: 'REP-root', StudentID: 'student-a', DuplicateOfReportID: null,
  CurrentStatus: 'Pending', SubmissionDate: new Date(NOW.getTime() - 60000),
  RiskLevel: 'Medium', IsEmergency: false, Latitude: 32.0391, Longitude: 35.7271,
  ProblemDescription: 'تسرب مياه من سقف المختبر قرب الباب (هاتف: 0791234567)',
  location, category,
};
const input = { ...base, StudentID: 'student-b', ReportID: 'REP-child',
  ProblemDescription: 'تسرب مياه من سقف المختبر قرب الباب (هاتف: 0795555555)' };
function candidateDb(rows) {
  return { hAZARD_REPORT: { findMany: async query => {
    assert.equal(query.where.DuplicateOfReportID, null);
    assert.equal(query.where.IsEmergency, false);
    assert.deepEqual(query.where.CurrentStatus.in, ['Pending','In Progress']);
    assert.equal(query.where.OR[1].RoomOrDetails, 'مختبر 300');
    assert.equal(query.where.OR[1].FloorLevel, 'الأول');
    assert.equal(query.where.OR[1].location.is.BuildingName, 'كلية الهندسة');
    return rows;
  } } };
}
const noAi = async () => null;

test('same specific incident, different reporter and phone, creates an exact text match', async () => {
  const m = await detectDuplicate(candidateDb([base]), input, NOW, noAi);
  assert.equal(m.method, 'EXACT');
  assert.equal(m.report.ReportID, 'REP-root');
  assert.equal(redactDescription(base.ProblemDescription), 'تسرب مياه من سقف المختبر قرب الباب');
});
test('same category but different room, building, floor, GPS, risk or status never merges', async () => {
  for (const changed of [
    {...base, location:{...location, RoomOrDetails:'مختبر 301'}},
    {...base, location:{...location, BuildingName:'كلية العلوم'}},
    {...base, location:{...location, FloorLevel:'الثاني'}},
    {...base, Latitude:32.041},
    {...base, RiskLevel:'Low'},
    {...base, CurrentStatus:'Resolved'},
    {...base, CurrentStatus:'Awaiting Inspection'},
    {...base, CurrentStatus:'Reopened'},
    {...base, IsEmergency:true},
    {...base, SubmissionDate:new Date(NOW.getTime()-86400001)},
    {...base, ChecklistItemID:5},
    {...base, DuplicateOfReportID:'REP-other'},
    {...base, StudentID:null},
    {...base, category:{...category, CategoryName:'أخرى'}},
  ]) assert.equal(await detectDuplicate(candidateDb([changed]),input,NOW,async()=>0),null);
});
test('unclear location, absent GPS, generic description, urgent reports and explicit recurrence are excluded before search', async () => {
  let queried = false;
  const db = {hAZARD_REPORT:{findMany:async()=>{queried=true;return[base];}}};
  for (const changed of [
    {...input, IsEmergency:true},
    {...input, RiskLevel:'High'},
    {...input, RiskLevel:'Critical'},
    {...input, Latitude:0, Longitude:0},
    {...input, location:{...location, RoomOrDetails:'موقع عام'}},
    {...input, location:{...location, FloorLevel:'غير محدد'}},
    {...input, ProblemDescription:'تسرب مياه'},
    {...input, ProblemDescription:'حريق ودخان من سقف المختبر'},
    {...input, ProblemDescription: input.ProblemDescription + ' (تكرار البلاغ: REP-closed)'},
  ]) {
    assert.equal(eligible(changed),false);
    assert.equal(await detectDuplicate(db,changed,NOW,async()=>0),null);
  }
  assert.equal(queried,false);
});
test('the room must be precise and the two GPS locations near each other', () => {
  assert.ok(distanceMetres(base,{...base,Latitude:32.0392}) < 40);
  assert.ok(distanceMetres(base,{...base,Latitude:32.041}) > 40);
  assert.equal(distanceMetres(base,{Latitude:0,Longitude:0}),Infinity);
});
test('Gemini may identify a paraphrase only from eligible candidates with an independent text signal', async () => {
  const paraphrase = {...input, ProblemDescription:'يوجد تسريب ماء من سقف المختبر قرب نفس الباب'};
  const match = await detectDuplicate(candidateDb([base]),paraphrase,NOW,async (text, candidates)=>{
    assert.ok(!text.includes('0795555555'));
    assert.ok(!candidates[0].includes('0791234567'));
    assert.equal(candidates.length,1);
    return 0;
  });
  assert.equal(match.method,'GEMINI');
  assert.equal(match.report.ReportID,base.ReportID);
  assert.equal(await detectDuplicate(candidateDb([base]),paraphrase,NOW,noAi),null);
});
test('different equipment numbers and entirely different problems cannot be overridden by the model', async () => {
  const first = {...base, ProblemDescription:'تسرب مياه من صنبور رقم 1 في المختبر'};
  const second = {...input, ProblemDescription:'تسرب مياه من صنبور رقم 2 في المختبر'};
  let called = false;
  assert.equal(await detectDuplicate(candidateDb([first]),second,NOW,async()=>{called=true;return 0;}),null);
  assert.equal(called,false);
  const other = {...input,ProblemDescription:'كسر زجاج نافذة جانبية'};
  assert.equal(await detectDuplicate(candidateDb([base]),other,NOW,async()=>0),null);
});
test('ambiguous exact matches, too many candidates, malformed model output and model outage are non-matches', async () => {
  assert.equal(await detectDuplicate(candidateDb([base,{...base,ReportID:'REP-other'}]),input,NOW,async()=>0),null);
  assert.equal(await detectDuplicate(candidateDb(Array(13).fill(base)),input,NOW,async()=>0),null);
  const para = {...input,ProblemDescription:'تسريب ماء من سقف المختبر قرب الباب'};
  assert.equal(await detectDuplicate(candidateDb([base]),para,NOW,async()=>5),null);
  assert.equal(await detectDuplicate(candidateDb([base]),para,NOW,async()=>{throw new Error('offline');}),null);
});
test('Gemini is opt-in, receives only descriptions and requires exactly one valid high-confidence selection', async () => {
  const env = { DUPLICATE_AI_ENABLED:'true', GEMINI_API_KEY:'fake-test-key', GEMINI_DUPLICATE_MODEL:'test-model' };
  let requests = 0;
  const fake = parsed => async (url, options) => {
    requests++;
    assert.ok(!url.includes('fake-test-key'));
    assert.equal(options.headers['x-goog-api-key'],'fake-test-key');
    const serialized = options.body;
    assert.ok(serialized.includes('redacted text'));
    assert.ok(!serialized.includes('StudentID'));
    return {ok:true,json:async()=>({candidates:[{content:{parts:[{text:JSON.stringify(parsed)}]}}]})};
  };
  assert.equal(await geminiMatch('redacted text',['candidate'],{...env,DUPLICATE_AI_ENABLED:'false'},fake({matches:[0],confidence:1})),null);
  assert.equal(requests,0);
  assert.equal(await geminiMatch('redacted text',['candidate'],env,fake({matches:[0],confidence:.96})),0);
  for (const bad of [{matches:[],confidence:.99},{matches:[0,1],confidence:.99},{matches:[1],confidence:.99},
    {matches:[0],confidence:.94},{matches:['0'],confidence:.99},{matches:[0],confidence:'1'}]) {
    assert.equal(await geminiMatch('redacted text',['candidate'],env,fake(bad)),null);
  }
  assert.equal(await geminiMatch('redacted text',['candidate'],env,async()=>{throw new Error('no network');}),null);
});

function memoryDb(catalogLocation = location) {
  const rows=[], notifications=[], locks=[], transactions=[];
  const tx = {
    rEPORT_DUPLICATE_LOCK: {upsert:async q=>{locks.push(q.where.LockKey);}},
    lOCATION: {findFirst:async()=>catalogLocation, findUnique: async ({where}) => where.LocationID === catalogLocation.LocationID ? catalogLocation : null},
    hAZARD_CATEGORY:{findFirst:async()=>category, findUnique: async ({where}) => where.CategoryID === category.CategoryID ? category : null},
    nOTIFICATION:{
      create:async({data})=>{notifications.push(data);return data;},
      createMany:async({data})=>{notifications.push(...data);return {count:data.length};},
    },
    sTATUS_TRACKING:{createMany:async({data})=>{
      for(const item of data)rows.find(r=>r.ReportID===item.ReportID).statusHistory.push({StatusName:item.StatusName});
      return {count:data.length};
    }},
    hAZARD_REPORT:{
      findMany:async({where})=> {
        if (typeof where.DuplicateOfReportID === 'string') {
          return rows.filter(r=>r.DuplicateOfReportID===where.DuplicateOfReportID && r.CurrentStatus!==where.CurrentStatus.not);
        }
        return rows.filter(r=>!r.DuplicateOfReportID);
      },
      findUnique:async({where})=>rows.find(r=>r.ReportID===where.ReportID),
      updateMany:async({where,data})=>{
        const matching=rows.filter(r=>where.ReportID.in.includes(r.ReportID) &&
          r.DuplicateOfReportID===where.DuplicateOfReportID && r.CurrentStatus!==where.CurrentStatus.not);
        matching.forEach(r=>Object.assign(r,data));
        return {count:matching.length};
      },
      update:async({where,data})=>{
        const row=rows.find(r=>r.ReportID===where.ReportID);
        const {statusHistory,...fields}=data;
        Object.assign(row,fields);
        if(statusHistory) row.statusHistory.push(statusHistory.create);
        return {...row};
      },
      create:async({data})=>{
        const {statusHistory,photos,notifications:notice,...fields}=data;
        const row={...fields, location: catalogLocation, category, statusHistory:[statusHistory.create],photos:photos?.create||[]};
        rows.push(row);notifications.push({ReportID:row.ReportID,...notice.create});
        return {...row};
      },
    },
  };
  return {rows, notifications, locks, transactions, tx,
    $transaction:async(fn,options)=>{transactions.push(options);return fn(tx);}};
}
const createData={
  buildingName: location.BuildingName, floorLevel: location.FloorLevel, roomOrDetails: location.RoomOrDetails,
  categoryName:category.CategoryName, problemDescription:input.ProblemDescription, riskLevel:'Medium',
  latitude:input.Latitude, longitude:input.Longitude, imageUrls:['https://example.invalid/photo.jpg'],
};
const options={clock:()=>NOW,semanticMatcher:noAi};
test('multiple students retain independent records and photos but generate only one supervisor notification and root', async () => {
  const db=memoryDb();
  const a=await createCampusReport(db,createData,'s-1',options);
  const b=await createCampusReport(db,createData,'s-2',options);
  const c=await createCampusReport(db,createData,'s-3',options);
  assert.equal(a.grouped,false);assert.equal(b.grouped,true);assert.equal(c.grouped,true);
  assert.notEqual(a.report.ReportID,b.report.ReportID);
  assert.equal(b.report.DuplicateOfReportID,a.report.ReportID);
  assert.equal(c.report.DuplicateOfReportID,a.report.ReportID);
  assert.equal(b.report.StudentID,'s-2');
  assert.equal(b.report.photos.length,1);
  assert.equal(db.rows.length,3);
  assert.equal(db.rows.filter(r=>!r.DuplicateOfReportID).length,1);
  assert.equal(db.notifications.filter(n=>n.ReceiverRole==='supervisor').length,1);
  assert.equal(db.notifications.filter(n=>n.ReceiverRole==='student').length,2);
  assert.equal(new Set(db.locks).size,1);
  assert.ok(db.transactions.every(t=>t.isolationLevel==='Serializable'));
  const response=studentReport(b.report);
  assert.equal(response.isGroupedDuplicate,true);
  assert.equal(response.DuplicateOfReportID,undefined);
  assert.equal(response.DuplicateLocationKey,undefined);
  assert.equal(response.StudentID,'s-2');
});
test('repair progress, inspection and closure propagate while separation preserves evidence', async () => {
  const db=memoryDb();
  const a=await createCampusReport(db,createData,'s-1',options);
  const b=await createCampusReport(db,createData,'s-2',options);
  const c=await createCampusReport(db,createData,'s-3',options);
  for(const status of ['In Progress','Awaiting Inspection','Resolved']) await updateReportStatus(db.tx,a.report.ReportID,status);
  assert.ok(db.rows.every(r=>r.CurrentStatus==='Resolved'));
  assert.equal(db.rows[1].statusHistory.length,4);
  assert.equal(db.notifications.filter(n=>n.ReportID===b.report.ReportID).length,4);
  assert.equal(approvedTask(db.rows[1]),null);
  assert.equal((await separateDuplicate(db,a.report.ReportID,b.report.ReportID,{role:'student'})).code,403);
  assert.equal((await separateDuplicate(db,'other-root',b.report.ReportID,{role:'supervisor'})).code,409);
  await separateDuplicate(db,a.report.ReportID,b.report.ReportID,{role:'supervisor'});
  assert.equal(db.rows[1].DuplicateOfReportID,null);
  assert.equal(db.rows[1].CurrentStatus,'Pending');
  assert.equal(db.rows[1].photos.length,1);
  assert.equal(db.rows[0].CurrentStatus,'Resolved');
  assert.equal(db.rows[2].ReportID,c.report.ReportID);
  assert.equal(db.rows[2].CurrentStatus,'Resolved');
  assert.equal((await separateDuplicate(db,a.report.ReportID,b.report.ReportID,{role:'supervisor'})).code,409);
});
test('a new report after the previous repair was closed remains independent', async()=>{
  const db=memoryDb();
  const a=await createCampusReport(db,createData,'s-1',options);
  await updateReportStatus(db.tx,a.report.ReportID,'Resolved');
  const b=await createCampusReport(db,createData,'s-2',options);
  assert.equal(b.grouped,false);
  assert.equal(b.report.CurrentStatus,'Pending');
});
test('serialization conflict is retried without creating a second report or notification', async()=>{
  const db=memoryDb();
  const orig=db.$transaction;let calls=0;
  db.$transaction=async(fn,opts)=>{
    if(calls++===0)throw Object.assign(new Error('conflict'),{code:'P2034'});
    return orig(fn,opts);
  };
  const result=await createCampusReport(db,createData,'s-1',options);
  assert.equal(result.grouped,false);
  assert.equal(calls,2);
  assert.equal(db.rows.length,1);
  assert.equal(db.notifications.length,1);
});
test('a report marked high or emergency remains a separate alert',async()=>{
  const db=memoryDb();
  await createCampusReport(db,createData,'s-1',options);
  const emergency=await createCampusReport(db,{...createData,isEmergency:true},'s-2',options);
  assert.equal(emergency.grouped,false);
  assert.equal(emergency.report.RiskLevel,'Critical');
  assert.equal(db.notifications.filter(n=>n.ReceiverRole==='supervisor').length,2);
});

test('canonical floor and room formatting support equivalent room labels, including Arabic numerals', async()=>{
  const variant={...base,location:{...location,FloorLevel:'1',RoomOrDetails:'مختبر٣٠٠'}};
  assert.equal((await detectDuplicate(candidateDb([variant]),input,NOW,noAi)).method,'EXACT');
});
test('long equipment serial numbers are never discarded from the local comparison',async()=>{
  const one={...base,ProblemDescription:'تسرب مياه من مضخة رقم 12345678'};
  const two={...input,ProblemDescription:'تسرب مياه من مضخة رقم 12345679'};
  assert.equal(await detectDuplicate(candidateDb([one]),two,NOW,async()=>0),null);
});

test('rating remains unique for the primary reporter even if a linked row contains a task-like payload',()=>{
  const task={TaskID:'T1',TaskStatus:'Verified',inspections:[{FinalDecision:'Approved',InspectionDate:NOW}]};
  assert.ok(approvedTask({CurrentStatus:'Resolved',maintenanceTasks:[task]}));
  assert.equal(approvedTask({CurrentStatus:'Resolved',DuplicateOfReportID:'REP-root',maintenanceTasks:[task]}),null);
});

// Merge regression: the team now stores floor/room on HAZARD_REPORT,
// not just the selected LOCATION. The physical location must remain precise.
const catalogBuilding = { ...location, FloorLevel: 'غير محدد', RoomOrDetails: 'موقع عام' };
const catalogData = {
  ...createData, locationId: location.LocationID, categoryId: category.CategoryID,
  buildingName: 'Untrusted client building label', categoryName: 'Untrusted client category',
};
test('catalog reports persist selected IDs and per-report details; same room groups', async () => {
  const db = memoryDb(catalogBuilding);
  db.tx.lOCATION.findFirst = async () => { throw new Error('must not create a catalog location'); };
  db.tx.hAZARD_CATEGORY.findFirst = async () => { throw new Error('must not create a catalog category'); };
  const a = await createCampusReport(db, catalogData, 's-1', options);
  const b = await createCampusReport(db, catalogData, 's-2', options);
  assert.equal(a.grouped, false);
  assert.equal(b.grouped, true);
  assert.equal(b.report.LocationID, location.LocationID);
  assert.equal(b.report.CategoryID, category.CategoryID);
  assert.equal(b.report.FloorLevel, 'الأول');
  assert.equal(b.report.RoomOrDetails, 'مختبر 300');
  assert.equal(b.report.DuplicateOfReportID, a.report.ReportID);
  assert.equal(new Set(db.locks).size, 1);
});
test('same catalog building, same description, but different room or floor never groups', async () => {
  const db = memoryDb(catalogBuilding);
  await createCampusReport(db, catalogData, 's-1', options);
  const otherRoom = await createCampusReport(db, {...catalogData, roomOrDetails: 'مختبر 301'}, 's-2', options);
  const otherFloor = await createCampusReport(db, {...catalogData, floorLevel: 'الثاني'}, 's-3', options);
  assert.equal(otherRoom.grouped, false);
  assert.equal(otherFloor.grouped, false);
  assert.equal(db.rows.filter(r=>!r.DuplicateOfReportID).length, 3);
  assert.equal(new Set(db.locks).size, 3);
});
test('catalog building defaults never substitute for missing explicitly submitted details', async () => {
  const db = memoryDb(location);
  await createCampusReport(db, catalogData, 's-1', options);
  for (const incomplete of [{floorLevel: ''}, {roomOrDetails: ''}, {floorLevel: '', roomOrDetails: ''}]) {
    const result = await createCampusReport(db, {...catalogData, ...incomplete}, 's-2', options);
    assert.equal(result.grouped, false);
    assert.equal(result.report.DuplicateLocationKey, null);
  }
  assert.equal(db.locks.length, 1);
});
test('incomplete or nonexistent catalog selection is rejected before creating a report', async () => {
  const db = memoryDb(catalogBuilding);
  for (const invalid of [{locationId: 999}, {categoryId: 999}, {categoryId: undefined}]) {
    await assert.rejects(createCampusReport(db, {...catalogData, ...invalid}, 's-1', options),
      {code: 'INVALID_REPORT_CATALOG'});
  }
  assert.equal(db.rows.length, 0);
  assert.equal(db.notifications.length, 0);
});
test('per-report details take priority over conflicting catalog location defaults', async () => {
  const old = {...base, FloorLevel: 'الأول', RoomOrDetails: 'مختبر 301'};
  const submitted = {...input, FloorLevel: 'الأول', RoomOrDetails: 'مختبر 300'};
  assert.equal(await detectDuplicate(candidateDb([old]), submitted, NOW, async()=>0), null);
});
