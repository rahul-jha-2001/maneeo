// Facebook's signup runs in this same tab and sends it back with ?code&state.
// A popup cannot report back on mobile Chrome, where its window.opener is null.
const query = new URLSearchParams(location.search);
const fragment = new URLSearchParams(location.hash.slice(1));
// Drop the handoff secret and the single-use code from the address and history.
history.replaceState(null, "", location.pathname);
// Saved in localStorage, not sessionStorage: Chrome on Android can open Facebook
// in a new tab, and Meta then sends that new tab back here.
const KEY = "maneeo_whatsapp_signup";
const config = document.querySelector("main").dataset;
const status = document.querySelector("#status");
const connect = document.querySelector("#connect");
const choices = document.querySelector("#choices");
let csrf;
const restart = "Start again from the Maneeo app.";
const messages = {
  setup_incomplete: "Maneeo’s Meta setup is incomplete. Please try again later.",
  ineligible: "This number isn’t eligible yet. Keep using WhatsApp Business and try again later.",
  linked: "Disconnect the other platform in WhatsApp Business, wait 15 minutes and try again.",
  disconnecting: "The other platform is still disconnecting. Try again later. It can take over a day.",
  no_business_app_number: "No eligible WhatsApp Business app number was found.",
  number_unavailable: "This number is already connected.",
  disconnect_first: "Disconnect the current number in Maneeo before connecting a different one."
};
function failed(error) {
  connect.hidden = true;
  choices.replaceChildren();
  status.textContent = messages[error?.code] || restart;
}
async function post(path, body) {
  const r = await fetch("/whatsapp/onboarding/"+path, {
    method:"POST", credentials:"same-origin", cache:"no-store",
    headers:{"Content-Type":"application/json", ...(csrf ? {"X-CSRF-Token":csrf} : {})},
    body:JSON.stringify(body)
  });
  const data = await r.json();
  if (!r.ok) throw {code:data.error?.code};
  return data;
}
function show(result) {
  connect.hidden = true;
  choices.replaceChildren();
  if (result.status === "choose_number") {
    status.textContent = "Choose the number to connect.";
    for (const n of result.numbers) {
      const button = document.createElement("button");
      button.textContent = [n.verified_name,n.display_phone_number].filter(Boolean).join(" · ");
      button.onclick = () => {
        choices.replaceChildren();
        status.textContent = "Connecting…";
        post("select",{phone_number_id:n.phone_number_id}).then(show,failed);
      };
      choices.append(button);
    }
  } else if (["processing","completed"].includes(result.status)) {
    status.textContent = "Return to Maneeo to check your connection and test the first reply.";
  } else {
    // Replayed sessions return the stored error code instead of a fresh reason.
    failed({code:result.reason ?? result.error_code});
  }
}

function saved() {
  try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; }
}
function dialog(session) {
  const params = new URLSearchParams({
    client_id:config.app, config_id:config.config, response_type:"code",
    override_default_response_type:"true", redirect_uri:session.redirect_uri, state:session.state,
    extras:JSON.stringify({setup:session.setup || {},featureType:"whatsapp_business_app_onboarding",sessionInfoVersion:"3"})
  });
  return `https://www.facebook.com/${config.version}/dialog/oauth?${params}`;
}

async function start() {
  // Coming back from Facebook without finishing reuses the redeemed handoff.
  let session = fragment.has("session") ? null : saved();
  if (!session) {
    const r = await post("handoff", {
      session_id:fragment.get("session"), handoff_secret:fragment.get("handoff")
    });
    session = {csrf:r.csrf_token, state:r.state, redirect_uri:r.redirect_uri, store_name:r.store_name, setup:r.setup};
    localStorage.setItem(KEY, JSON.stringify(session));
  }
  csrf = session.csrf;
  document.querySelector("#store").textContent = session.store_name;
  status.textContent = "Use the number you already use in WhatsApp Business. Keep your phone nearby to confirm.";
  document.querySelector("#guide").hidden = false;
  connect.hidden = false;
  connect.onclick = () => {
    connect.disabled = true;
    status.textContent = "Opening Facebook…";
    location.assign(dialog(session));
  };
  // Back from Facebook may restore this page from the cache with the button still disabled.
  addEventListener("pageshow", event => { if (event.persisted) connect.disabled = false; });
}

async function returned() {
  document.querySelector("#guide").hidden = true;
  const session = saved();
  localStorage.removeItem(KEY);
  if (!session || query.get("state") !== session.state) throw {};
  csrf = session.csrf;
  document.querySelector("#store").textContent = session.store_name;
  if (!query.get("code")) {
    // Facebook sends ?error=… when the owner backs out of signup.
    show(await post("cancel", {}));
    return;
  }
  status.textContent = "Connecting…";
  show(await post("return", {code:query.get("code"), state:session.state}));
}

(query.has("state") ? returned() : start()).catch(failed);
