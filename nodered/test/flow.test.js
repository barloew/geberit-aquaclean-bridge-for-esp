// Runs the function nodes of nodered/flow.json against messages as the bridge's firmware publishes them.
//   node --test nodered/test/*.test.js
// Topics and discovery keys as in ESPHome's MQTT component: text sensors are published under "sensor", and the
// discovery messages use Home Assistant's abbreviations ("cmd_t", "stat_t", "ops", "dev", ...).
"use strict";
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");

const nodes = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "flow.json"), "utf8"));
const byName = (name) => nodes.find((n) => n.type === "function" && n.name.startsWith(name));

function store() {
    const data = {};
    return { get: (k) => data[k], set: (k, v) => { data[k] = v; } };
}

function bridge() {
    const flow = store(), global = store(), errors = [];
    const node = { status() {}, warn() {}, error(text) { errors.push(text); } };
    const run = (code, msg) => new Function("msg", "node", "flow", "global", code)(msg, node, flow, global);
    run(byName("Entity tables").initialize, {});
    run(byName("Apply settings").func, { payload: {} });
    return {
        errors, global,
        receive: (topic, payload) => {
            const text = typeof payload === "string" ? payload : JSON.stringify(payload);
            return run(byName("Decode").func, { topic, payload: text });
        },
        send: (topic, payload) => run(byName("Encode").func, { topic, payload }),
        discover(component, id, extra = {}, withState = true) {
            const base = `aquaclean/${component}/${id}`;
            const cfg = Object.assign({ name: id, dev: { ids: "aabbccddeeff", name: "Geberit AquaClean Bridge" } }, extra);
            if (withState) cfg.stat_t = `${base}/state`;
            if (!["sensor", "binary_sensor", "event"].includes(component)) cfg.cmd_t = `${base}/command`;
            return this.receive(`homeassistant/${component}/aquaclean-f54ac0/${id}/config`, cfg);
        }
    };
}

test("a button works as soon as its discovery message has arrived", () => {
    const b = bridge();
    assert.strictEqual(b.send("shower_toggle", true), null);
    assert.strictEqual(b.errors.length, 1);
    b.discover("button", "start_or_stop_shower", {}, false);  // a button has no state topic
    const out = b.send("shower_toggle", true);
    assert.deepStrictEqual([out.topic, out.payload], ["aquaclean/button/start_or_stop_shower/command", "PRESS"]);
    assert.strictEqual(b.errors.length, 1);
});

test("text sensors arrive under their own key, as text", () => {
    const b = bridge();
    const [out] = b.receive("aquaclean/sensor/model/state", "AquaClean Sela");
    assert.strictEqual(out.topic, "model");
    assert.strictEqual(out.payload, "AquaClean Sela");
    assert.strictEqual(out.aquaclean.kind, "text_sensor");
    assert.ok(out.aquaclean.known);
    const [digits] = b.receive("aquaclean/sensor/model/state", "146");
    assert.strictEqual(digits.payload, "146");  // text that looks like a number stays text
});

test("status texts become the option number", () => {
    const b = bridge();
    const [out, , alarm] = b.receive("aquaclean/sensor/bridge_health/state", "Recovering");
    assert.deepStrictEqual([out.topic, out.payload, out.aquaclean.label], ["bridge_health", 2, "Recovering"]);
    assert.ok(alarm);
});

test("numbers stay numbers, unknown text stays text", () => {
    const b = bridge();
    assert.strictEqual(b.receive("aquaclean/sensor/free_memory/state", "61234")[0].payload, 61234);
    assert.strictEqual(b.receive("aquaclean/sensor/something_new/state", "hello")[0].payload, "hello");
    assert.strictEqual(b.receive("aquaclean/sensor/something_new/state", "12.5")[0].payload, 12.5);
    assert.strictEqual(b.receive("aquaclean/sensor/something_newer/state", "nan")[0].payload, null);
});

test("limits, options, unit and device come from the abbreviated discovery message", () => {
    const b = bridge();
    b.discover("number", "water_temperature", { min: 0, max: 5, step: 1, unit_of_meas: "x" });
    assert.strictEqual(b.send("water_temperature", 3).payload, "3");
    assert.strictEqual(b.send("water_temperature", 9), null);
    b.discover("select", "orientation_light_color", { ops: ["Eins", "Zwei", "Drei"] });
    assert.strictEqual(b.send("light_color", 1).payload, "Zwei");  // the bridge's own option text
    const [out] = b.receive("aquaclean/number/water_temperature/state", "4");
    assert.deepStrictEqual([out.payload, out.aquaclean.unit], [4, "x"]);
});

test("full discovery keys are understood too, other devices are ignored", () => {
    const b = bridge();
    b.receive("homeassistant/button/x/start_or_stop_shower/config",
        { name: "Shower", command_topic: "aquaclean/button/start_or_stop_shower/command" });
    assert.ok(b.send("shower_toggle", true));
    const c = bridge();
    c.receive("homeassistant/button/x/start_or_stop_shower/config", { name: "Shower", cmd_t: "other/button/start_or_stop_shower/command" });
    assert.strictEqual(c.send("shower_toggle", true), null);
});

test("light, binary sensor and remote control button", () => {
    const b = bridge();
    assert.strictEqual(b.receive("aquaclean/event/remote_control_button/state", { event_type: "arrow_up_long" })[1].payload,
        "arrow_up_long");
    b.receive("aquaclean/light/orientation_light/state", { state: "OFF" });
    assert.strictEqual(b.send("orientation_light", "toggle").payload, '{"state":"ON"}');
    assert.strictEqual(b.receive("aquaclean/binary_sensor/shower_active/state", "ON")[0].payload, true);
});
