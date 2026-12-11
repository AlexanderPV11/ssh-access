// Phone access: a switch for this computer's SSH server, which the Herdr phone app connects to.
// status.ps1 reads the state; switch.ps1 changes it and asks for administrator rights.
import { View, div } from "gpui-kit";
import { v_flex, h_flex } from "gpui-base";
import { appHome, exec, readTextFile, theme, props, closeOverlay, checking } from "herdr";

const HOURS = [[2, "2 horas"], [8, "8 horas"], [0, "Sin límite"]];
const folder = () => `${appHome()}/mods/phone-access`;
const stateFile = () => `${appHome()}/data/phone-access.json`;
const powershell = (script, args, timeout) =>
  exec("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", `${folder()}/${script}`, ...args], { timeout });

// "queda 7 h 59 min", or why there is no countdown.
export function remaining(until, now) {
  if (!until) return "Sin apagado automático: hasta que lo apagues o reinicies.";
  const min = Math.ceil((until - now) / 60000);
  if (min <= 0) return "Apagándose…";
  return `Se apaga solo en ${min >= 60 ? `${Math.floor(min / 60)} h ` : ""}${min % 60} min.`;
}

export default class PhoneAccess extends View {
  init(_props, cx) {
    this.info = null; this.until = 0; this.hours = 8; this.busy = false; this.reading = false; this.error = "";
    if (checking()) return;
    this.load(cx);
    cx.timer.every(4000, (cx) => this.load(cx));
  }

  load(cx) {
    if (this.reading) return;
    this.reading = true;
    cx.spawn(async (cx) => {
      try {
        const out = await powershell("status.ps1", [], 30000);
        if (out.code !== 0) throw new Error(out.stderr.trim() || `código ${out.code}`);
        this.info = JSON.parse(out.stdout);
        const state = await readTextFile(stateFile());
        this.until = state ? JSON.parse(state).until ?? 0 : 0;
      } catch (e) { this.error = `No pude leer el estado: ${String(e?.message ?? e)}`; }
      this.reading = false;
      cx.notify();
    });
  }

  flip(cx) {
    if (this.busy || !this.info?.installed) return;
    const action = this.info.on ? "off" : "on";
    this.busy = true; this.error = "";
    cx.spawn(async (cx) => {
      try {
        const out = await powershell("switch.ps1", ["-Action", action, "-Hours", String(this.hours), "-State", stateFile()], 180000);
        if (out.code !== 0) this.error = out.stderr.trim() || "No se pudo cambiar.";
      } catch (e) { this.error = String(e?.message ?? e); }
      this.busy = false;
      this.load(cx);
      cx.notify();
    });
    cx.notify();
  }

  button(t, id, label, action, active) {
    return h_flex().id(id).h(28).px(12).flex_none().items_center().justify_center().rounded(7).border_1()
      .border_color(active ? t.accent : t.border).when(Boolean(active), (el) => el.bg(t.selected))
      .text_size(12).cursor_pointer().hover((s) => s.bg(t.hover))
      .on_click((_e, cx) => action(cx)).child(label);
  }

  row(t, label, value) {
    return h_flex().flex_none().gap(10)
      .child(div().w(80).flex_none().text_color(t.dim).child(label))
      .child(div().flex_1().min_w(0).font_semibold().child(value));
  }

  render(_cx) {
    const t = theme(), info = this.info, on = Boolean(info?.on);
    const status = !info ? "Consultando…" : !info.installed ? "El servidor SSH no está instalado"
      : this.busy ? "Esperando el permiso de Windows…" : on ? "Encendido" : "Apagado";
    return v_flex().id("phone-access").size_full().p(16).gap(12).bg(t.popover).text_color(t.foreground).text_size(12.8)
      .child(h_flex().flex_none().items_center().gap(8)
        .child(div().flex_1().text_size(15).font_bold().child("Acceso desde el celular"))
        .child(this.button(t, "pa-close", "Cerrar", () => closeOverlay(props()?.overlay))))
      .child(h_flex().id("pa-switch").flex_none().items_center().gap(12).p(12).rounded(10).border_1()
        .border_color(on ? t.done : t.border).cursor_pointer().hover((s) => s.bg(t.hover))
        .on_click((_e, cx) => this.flip(cx))
        .child(h_flex().w(46).h(26).flex_none().p(3).rounded(13).bg(on ? t.done : t.border)
          .when(on, (el) => el.justify_end())
          .child(div().size(20).rounded(10).bg(t.foreground)))
        .child(div().flex_1().min_w(0).text_size(14).font_semibold().child(status)))
      .when(!on, (el) => el.child(v_flex().flex_none().gap(6)
        .child(div().text_size(11).text_color(t.dim).child("Al encender, apagar solo después de"))
        .child(h_flex().gap(6).children(HOURS.map(([hours, label]) =>
          this.button(t, `pa-hours-${hours}`, label, (cx) => { this.hours = hours; cx.notify(); }, this.hours === hours))))))
      .when(on, (el) => el.child(div().flex_none().text_size(12).text_color(t.muted).child(remaining(this.until, Date.now()))))
      .when(Boolean(info), (el) => el.child(v_flex().flex_none().gap(6).p(12).rounded(10).bg(t.background)
        .child(div().text_size(11).text_color(t.dim).child("Datos para la app de Herdr"))
        .child(this.row(t, "Address", info.address ?? "Tailscale sin conexión"))
        .child(this.row(t, "User", info.user))
        .child(this.row(t, "Port", "22"))))
      .when(on, (el) => el.child(div().flex_none().text_color(info.from.length ? t.done : t.dim)
        .child(info.from.length ? `Conectado ahora: ${info.from.join(", ")}` : "Nadie conectado.")))
      .when(Boolean(this.error), (el) => el.child(div().flex_none().text_size(12).text_color(t.blocked).child(this.error)));
  }
}
