import {signup} from "./events.mjs";

const fragment = new URLSearchParams(location.hash.slice(1));
history.replaceState(null, "", location.pathname);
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

async function init() {
  const session = await post("handoff", {
    session_id:fragment.get("session"), handoff_secret:fragment.get("handoff")
  });
  csrf = session.csrf_token;
  document.querySelector("#store").textContent = session.store_name;
  status.textContent = "Use the number you already use in WhatsApp Business. Keep your phone nearby to confirm.";
  const flow = signup(post, show);
  window.addEventListener("message", event => flow.message(event).catch(failed));
  window.fbAsyncInit = () => {
    FB.init({appId:config.app, version:config.version, xfbml:false, cookie:false});
    connect.hidden = false;
    connect.onclick = () => {
      connect.disabled = true;
      status.textContent = "Finish setup in Facebook and confirm on your phone.";
      FB.login(result => {
        const code = result.authResponse?.code;
        if (code) flow.code(code).catch(failed);
        else connect.disabled = false;
      }, {config_id:config.config, response_type:"code", override_default_response_type:true,
          extras:{setup:{},featureType:"whatsapp_business_app_onboarding",sessionInfoVersion:"3"}});
    };
  };
  const script = document.createElement("script");
  script.src = "https://connect.facebook.net/en_US/sdk.js";
  script.onerror = failed;
  document.head.append(script);
}
init().catch(failed);
