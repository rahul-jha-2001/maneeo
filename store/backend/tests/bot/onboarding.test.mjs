import test from "node:test";
import assert from "node:assert/strict";

// Run page.mjs against stub browser objects. Each run imports a fresh copy.
let run = 0;
async function page(t, {search="", hash="", stored=null, reply=()=>({})}) {
  const status = {}, connect = {}, store = {}, guide = {hidden:true}, calls = [], storage = new Map();
  if (stored) storage.set("maneeo_whatsapp_signup", JSON.stringify(stored));
  const elements = {main:{dataset:{app:"app", config:"cfg", version:"v23.0"}},
    "#status":status, "#connect":connect, "#store":store, "#guide":guide, "#choices":{replaceChildren(){}}};
  const location = {search, hash, pathname:"/whatsapp/onboarding", assign(url){location.went=url;}};
  const stubs = {
    location, history:{replaceState(){}},
    document:{querySelector:key=>elements[key], createElement:()=>({})},
    localStorage:{getItem:k=>storage.get(k) ?? null, setItem:(k,v)=>storage.set(k,v),
      removeItem:k=>storage.delete(k)},
    addEventListener(){},
    fetch:async (path, init) => {
      const body = JSON.parse(init.body);
      calls.push({path:path.split("/").pop(), body, csrf:init.headers["X-CSRF-Token"]});
      return {ok:true, json:async()=>reply(path.split("/").pop(), body)};
    }
  };
  for (const [key, value] of Object.entries(stubs)) {
    const original = Object.getOwnPropertyDescriptor(globalThis, key);
    Object.defineProperty(globalThis, key, {value, configurable:true, writable:true});
    t.after(() => original ? Object.defineProperty(globalThis, key, original) : delete globalThis[key]);
  }
  await import("../../src/bot/onboarding/static/page.mjs?" + run++);
  await new Promise(resolve => setTimeout(resolve, 0));
  return {status, connect, store, guide, calls, storage, location};
}
const saved = {csrf:"csrf", state:"st", redirect_uri:"https://shop.test/whatsapp/onboarding", store_name:"Shop"};

test("Connect opens Facebook's signup in the same tab", async t => {
  const p = await page(t, {hash:"#session=s1&handoff=h1", reply:()=>({
    csrf_token:"csrf", state:"st", redirect_uri:saved.redirect_uri, store_name:"Shop"})});
  assert.deepEqual(p.calls.map(c=>c.path), ["handoff"]);
  assert.equal(p.store.textContent, "Shop");
  assert.equal(p.connect.hidden, false);
  p.connect.onclick();
  const url = new URL(p.location.went);
  assert.equal(url.origin + url.pathname, "https://www.facebook.com/v23.0/dialog/oauth");
  const q = url.searchParams;
  assert.equal(q.get("client_id"), "app");
  assert.equal(q.get("config_id"), "cfg");
  assert.equal(q.get("response_type"), "code");
  assert.equal(q.get("redirect_uri"), saved.redirect_uri);
  assert.equal(q.get("state"), "st");
  assert.equal(JSON.parse(q.get("extras")).featureType, "whatsapp_business_app_onboarding");
  assert.deepEqual(JSON.parse(p.storage.get("maneeo_whatsapp_signup")), saved);
});

test("the handoff's business details prefill Meta's form", async t => {
  const setup = {business:{name:"Shop", website:"https://maneeo.shop/s/shop-k7m2"}};
  const p = await page(t, {hash:"#session=s1&handoff=h1", reply:()=>({
    csrf_token:"csrf", state:"st", redirect_uri:saved.redirect_uri, store_name:"Shop", setup})});
  p.connect.onclick();
  const extras = new URL(p.location.went).searchParams.get("extras");
  assert.deepEqual(JSON.parse(extras).setup, setup);
  assert.deepEqual(JSON.parse(p.storage.get("maneeo_whatsapp_signup")), {...saved, setup});
});

test("the step guide shows before Connect and not on the return", async t => {
  assert.equal((await page(t, {stored:saved})).guide.hidden, false);
  const back = await page(t, {search:"?code=abc&state=st", stored:saved,
    reply:()=>({status:"processing"})});
  assert.equal(back.guide.hidden, true);
});

test("coming back without finishing reuses the redeemed handoff", async t => {
  const p = await page(t, {stored:saved});
  assert.deepEqual(p.calls, []);
  assert.equal(p.connect.hidden, false);
});

test("the returned code is sent with its state and the outcome shown", async t => {
  const p = await page(t, {search:"?code=abc&state=st", stored:saved,
    reply:()=>({status:"processing"})});
  assert.deepEqual(p.calls, [{path:"return", body:{code:"abc", state:"st"}, csrf:"csrf"}]);
  assert.match(p.status.textContent, /Return to Maneeo/);
  assert.equal(p.storage.size, 0);
});

test("a failed return shows the specific recovery message", async t => {
  const p = await page(t, {search:"?code=abc&state=st", stored:saved,
    reply:()=>({status:"failed", error_code:"number_unavailable"})});
  assert.equal(p.status.textContent, "This number is already connected.");
});

test("a mismatched state is never sent", async t => {
  for (const stored of [saved, null]) {
    const p = await page(t, {search:"?code=abc&state=forged", stored});
    assert.deepEqual(p.calls, []);
    assert.equal(p.status.textContent, "Start again from the Maneeo app.");
  }
});

test("backing out of Facebook cancels the session", async t => {
  const p = await page(t, {search:"?error=access_denied&state=st", stored:saved,
    reply:()=>({status:"cancelled"})});
  assert.deepEqual(p.calls.map(c=>c.path), ["cancel"]);
});
