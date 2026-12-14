// Run with Node 20+ against fresh local demo-pneuma emulators only.
const assert = require('node:assert/strict');
const auth = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:';
const root = 'projects/demo-pneuma/databases/(default)/documents';
const db = 'http://127.0.0.1:8086/v1/' + root;
const password = 'Demo-Only-321!';
async function call(url, token, body, status = 200, method = 'POST') {
  const headers = {'Content-Type':'application/json'};
  if (token) headers.Authorization = 'Bearer ' + token;
  const res = await fetch(url, {headers, method, redirect:'error', body:JSON.stringify(body)});
  const data = await res.json();
  assert.equal(res.status, status, url.split('?')[0] + ' ' + res.status + ' ' + (data.error?.message || ''));
  return data;
}
async function account(name) {
  const login = {email:name+'@example.test',password,returnSecureToken:true};
  const result = await call(auth+'signUp?key=demo-pneuma-local', null, login);
  // Simulate verification in the Auth emulator. App requests use ordinary sign-in tokens.
  await call(auth+'update?key=demo-pneuma-local','owner',{localId:result.localId,emailVerified:true,displayName:name});
  const signed = await call(auth+'signInWithPassword?key=demo-pneuma-local',null,login);
  assert.equal(signed.localId,result.localId);
  return {uid:signed.localId, token:signed.idToken};
}
function value(v) {
  if (Array.isArray(v)) return {arrayValue:{values:v.map(value)}};
  if (typeof v === 'object') return {mapValue:{fields:fields(v)}};
  if (typeof v === 'boolean') return {booleanValue:v};
  if (typeof v === 'number') return {integerValue:String(v)};
  return {stringValue:v};
}
function fields(obj) {
  return Object.fromEntries(Object.entries(obj).map(([k,v])=>[k,value(v)]));
}
const fixture = (path, data) => call(db+'/'+path,'owner',{fields:fields(data)},200,'PATCH');
async function run() {
  const a = await account('alex'), b = await account('riley'), c = await account('sam');
  console.log('PASS Three emulator accounts registered and signed in.');
  // Seed membership as fixtures so the visibility checks run with known roles.
  const ids = Array.from({length:6},(_,i)=>'demo'+(i+1));
  for (const id of ids) {
    await fixture('circles/'+id,{name:'Group '+id.slice(-1),adminId:a.uid,isPublic:false,
      defaultFullAccess:false,memberIds:[a.uid,b.uid],access:{[a.uid]:'full',[b.uid]:'restricted'}});
  }
  for (const user of [a,b,c]) {
    await fixture('memberships/'+user.uid,{circleIds:user===c?[]:ids});
    await fixture('communityAcceptances/'+user.uid,{adult:true,version:'2026-10-02',acceptedAt:new Date().toISOString()});
  }
  async function publish(who,id,circleIds,isPublic,status=200) {
    const post = {authorId:who.uid,kind:'prayer',title:'Demo '+id,description:'A quiet week to focus.',
      days:100,tags:{},isPublic,answered:false,circleIds};
    await call(db+':commit',who.token,{writes:[{update:{name:root+'/posts/'+id,fields:fields(post)},
      updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],currentDocument:{exists:false}}]},status);
  }
  const read = (who,id,status) => call(db+'/posts/'+id,who?.token,undefined,status,'GET');
  await publish(a,'private',[],false);
  await read(a,'private',200);
  await read(b,'private',403);
  await read(c,'private',403);
  console.log('PASS Private prayer persisted and denied both other accounts.');
  await publish(a,'circle',ids.slice(0,5),false);
  await read(b,'circle',200);
  await read(c,'circle',403);
  await publish(b,'restricted',[ids[0]],false,403);
  await publish(a,'six',ids,false,403);
  console.log('PASS Five Circles accepted, member read allowed, outsider read denied, restricted write and sixth Circle denied.');
  await publish(a,'public',[],true);
  await read(c,'public',200);
  await read(null,'public',403);
  await call(db+'/posts/public?updateMask.fieldPaths=isPublic',a.token,{fields:fields({isPublic:false})},200,'PATCH');
  await read(c,'public',403);
  console.log('PASS Public read for signed-in outsider, signed-out denial and public-to-private change.');
}
run().catch(e=>{console.error(e.message);process.exitCode=1});
