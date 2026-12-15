export function parseEvent({origin, data}) {
  try {
    const url = new URL(origin);
    if (url.protocol !== "https:" ||
        !(url.hostname === "facebook.com" || url.hostname.endsWith(".facebook.com"))) return null;
    const value = typeof data === "string" ? JSON.parse(data) : data;
    if (value?.type !== "WA_EMBEDDED_SIGNUP" || !value.data) return null;
    return value;
  } catch {
    return null;
  }
}

export function signup(post, show) {
  let stopped = false;
  let exchange, finish, waba;
  async function joined() {
    if (!exchange || !finish || stopped) return;
    stopped = true;
    const [, outcome] = await Promise.all([exchange, finish]);
    // Finish can be acknowledged before the code arrives. Replay for the picker.
    show(outcome.status === "processing" ? await post("complete", {waba_id:waba}) : outcome);
  }
  return {
    async code(code) {
      if (stopped || exchange || !code) return;
      exchange = post("code", {code});
      await exchange;
      await joined();
    },
    async message(event) {
      const value = parseEvent(event);
      if (!value || stopped) return;
      const {data} = value;
      if (value.event === "FINISH_WHATSAPP_BUSINESS_APP_ONBOARDING" && data.waba_id && !finish) {
        waba = data.waba_id;
        finish = post("complete", {waba_id:waba});
        await finish;
        await joined();
      } else if (value.event === "CANCEL" || value.event === "ERROR") {
        stopped = true;
        const error = value.event === "ERROR";
        show(await post(error ? "error" : "cancel", error ? {
          error_code:data.error_code, error_message:data.error_message
        } : {}));
      }
    }
  };
}
