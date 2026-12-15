import test from "node:test";
import assert from "node:assert/strict";

const flow = await import("../../src/bot/onboarding/static/events.mjs").catch(e=>{
  if(e.code!=="ERR_MODULE_NOT_FOUND")throw e;
  return {};
});
function event(event, data, origin="https://www.facebook.com") {
  return {origin,data:JSON.stringify({type:"WA_EMBEDDED_SIGNUP",event,data})};
}
const done=event("FINISH_WHATSAPP_BUSINESS_APP_ONBOARDING",{waba_id:"47"});
test("only HTTPS Facebook signup events are trusted",()=>{
  assert.ok(flow.parseEvent);
  for(const origin of ["null","https://evilfacebook.com","http://facebook.com","https://facebook.com.example.org"]) {
    assert.equal(flow.parseEvent({...done,origin}),null);
  }
  assert.equal(flow.parseEvent({...done,data:"{}"}),null);
  assert.equal(flow.parseEvent({...done,origin:"https://facebook.com"}).data.waba_id,"47");
});
for (const codeFirst of [true,false]) test("join callbacks, code first "+codeFirst,async()=>{
  assert.ok(flow.signup);
  let seen=false, picker;
  const session=flow.signup(async (path,data)=>{
    if(path==="code"){seen=true;assert.equal(data.code,"fast");return {status:"code_received"};}
    assert.equal(data.waba_id,"47");
    return seen?{status:"choose_number",numbers:[{phone_number_id:"1"}]}:{status:"processing"};
  },data=>picker=data);
  if(codeFirst){await session.code("fast");assert.ok(seen);await session.message(done);}
  else {await session.message(done);await session.code("fast");}
  assert.equal(picker.status,"choose_number");
});
test("cancellation and errors close the flow",async()=>{
  assert.ok(flow.signup);
  for(const type of ["CANCEL","ERROR"]){
    let calls=[];
    const session=flow.signup(async path=>{calls.push(path);return {}},()=>{});
    await session.message(event(type,{error_code:3441077,error_message:"ineligible"}));
    await session.message(done);
    assert.deepEqual(calls,[type.toLowerCase()]);
  }
});

test("a replayed failure shows the specific recovery message", async t => {
  // Exercise the browser callbacks without loading Facebook's SDK.
  const status = {}, connect = {};
  const elements = {main:{dataset:{}}, "#status":status, "#connect":connect,
    "#choices":{replaceChildren(){}}, "#store":{}};
  let message;
  const stubs = {
    location:{hash:"",pathname:"/"}, history:{replaceState(){}},
    document:{querySelector:key=>elements[key],createElement:()=>({}),head:{append(){}}},
    window:{addEventListener:(_,handler)=>{message=handler;}},
    FB:{init(){},login(callback){callback({authResponse:{code:"fake"}});}},
    fetch:async path=>({ok:true,json:async()=>path.endsWith("/complete")
      ? {status:"failed",error_code:"number_unavailable"} : {}})
  };
  for(const [key,value] of Object.entries(stubs)){
    const original=Object.getOwnPropertyDescriptor(globalThis,key);
    Object.defineProperty(globalThis,key,{value,configurable:true});
    t.after(()=>original?Object.defineProperty(globalThis,key,original):delete globalThis[key]);
  }
  await import("../../src/bot/onboarding/static/page.mjs");
  window.fbAsyncInit();
  connect.onclick();
  await message(done);
  assert.equal(status.textContent,"This number is already connected.");
});
