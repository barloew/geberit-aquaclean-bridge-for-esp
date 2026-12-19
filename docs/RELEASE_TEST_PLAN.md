# Release conditions and test plan: ESPHome 2027.1 and separate devices over MQTT

For the maintainer. Covers issue #6 (separate devices over MQTT) and #7 (ESPHome 2026.11 and newer). The field
test plan for users is [TEST_PLAN.md](TEST_PLAN.md); the general release steps are in
[MAINTAINERS.md](MAINTAINERS.md), section 5. State of 2026-12-19.

## 1. Decision

**Nothing is built, ported, merged or released for this work before ESPHome 2027.1 is out as a stable version.** No work
on `dev` or on a beta: both can still change, a port would have to be checked again anyway, and users gain nothing in
the meantime. Until then `main`, CI and the web-installer firmware stay on ESPHome 2026.10.2 with v1.38.0.

After that, three parts, in this order:

| Part | Content | Firmware release |
|---|---|---|
| **A** | Node-RED flow: buttons and text sensors | no; first, because it stands on its own |
| **B** | Component works with ESPHome 2027.1 (#7) | together with C |
| **C** | Separate devices over MQTT (#6) | together with B |

B and C go out as **one** release: both raise the minimum ESPHome version, and #6 changes topics, so users update once.

Accepted consequences of waiting:

- Own YAML builds need ESPHome 2026.10.x until the release (#7); the web-installer firmware is not affected.
- Buttons and text sensors in the Node-RED flow stay broken until part A.
- Errors in ESPHome 2027.1 that affect the bridge are found after its release, not during the beta.

The only reason to start earlier: ESPHome 2026.10.x can no longer be installed, or has a security problem that affects
the bridge. That is a new decision by the maintainer, not an automatic exception.

## 2. What is known

Compile checks on an AtomS3 Lite configuration, with `tools/compile_check`:

| Firmware | ESPHome | ESP-IDF | MQTT | Native API | Apple Home |
|---|---|---|---|---|---|
| `main` | 2026.10.2 | 5.5.6 | builds | builds | builds |
| `main` + `relation` | 2026.11.3 | 5.5.6 | fails (B1) | fails (B1, B2) | not tried |
| `main` + `relation` | 2026.12.1 | 6.1.1 | fails (B1, B3, B4) | not tried | not tried |
| trial port + #6 | 2027.1.0-dev | 5.5.6 | builds | not tried | builds |
| trial port + #6 | 2027.1.0-dev | 6.1.1 | builds | fails (B2) | fails (B4) |

The trial port is throwaway: it leaves out B3. `esphome config` passes in all these cases, so **a green `validate.yml`
does not show that the firmware compiles**.

Work for part B, as found on 2026-12-19 in `dev`; to be checked again on the stable version:

| | Blocker | Since | Remark |
|---|---|---|---|
| B0 | `relation` is required on sub-devices | 2026.11 | `via` or `child`: to be decided in test N2. Invalid on 2026.10. |
| B1 | `str_sprintf` is no longer included through `helpers.h` | 2026.11 | include `esphome/core/alloc_helpers.h` |
| B2 | Home Assistant action fields take `ProgmemStringRef` | 2026.11 | `maintenance.cpp`, native API only |
| B3 | The list of sub-devices is constant | 2026.12 | the hidden *Physical maintenance* device swaps its slot in that list; needs another design |
| B4 | `mbedtls/aes.h` is gone in ESP-IDF 6 | 2026.12 | `users.cpp` (recognition) and `homekit_sdk` (AES; SHA and big numbers also use mbedTLS directly) |
| B5 | Entity keys are made from the raw name | 2026.12 | the key override for languages without Latin letters no longer has any effect; no build error |
| B6 | `set_internal()` after setup is removed | 2027.3 | same mechanism as B3: solve both at once |

**ESP-IDF choice.** Start with `framework: version: 5.5.6` in the board packages: it takes B4 out of this release and
keeps Bluetooth, Wi-Fi and Apple Home on the framework that is in use now. ESPHome calls this "not the recommended
version", so the move to ESP-IDF 6 becomes a follow-up of its own.

## 3. Conditions

### 3.1 When to start

Start when **all three** are true; check them, don't go by the date:

1. ESPHome 2027.1.0 or a later 2027.1.x is on PyPI as a stable version (no `b` or `dev` in the number).
2. That version contains `sub_device_topics` (`grep sub_device_topics` in its `components/mqtt/__init__.py`). If it was
   moved to a later release, this whole plan moves with it.
3. There is time to finish: the maintainer is available for the tests on the Sela and for a week after the release.

ESPHome's rhythm of the last months points to around 20 January 2027; that is an estimate, not an announced date.

| Step | Work | Continue when |
|---|---|---|
| 1 | Read the 2027.1 release notes; repeat the compile table of section 2 on the stable version | the list of blockers is up to date |
| 2 | Part A: tests 4.A, update the Flow Library | A1–A5 and A8 are PASS |
| 3 | Part B: port, on a branch | compile matrix 4.B green |
| 4 | Part C: rebase the prepared patch, check it against the released ESPHome code | 4.B green again, 4.D on a test broker PASS |
| 5 | Tests on the Sela, controllers, update and way back | all tests marked **R** are PASS |
| 6 | Release | every gate in 3.2 |

### 3.2 Release gates (all required)

1. **The start conditions of 3.1 still hold** for the exact ESPHome version that is released with.
2. **Upstream has settled.** 2027.1.1 is out, or 2027.1.0 is at least 7 days old, with no open regression in `mqtt`,
   `esp32_ble`, `ble_client`, `api` or `web_server` that affects the bridge.
3. **Part B is complete.** B0–B3 and B5 are solved; B4 is solved, or ESP-IDF 5.5.6 is set in every board package.
4. **The compile matrix is green** (section 4.B), on the exact version that `build.yml` uses.
5. **CI is green**, with the same ESPHome version in `gen_firmware.py`, `build.yml` and `validate.yml`.
6. **Tested on the Sela**: all tests marked **R** in section 4 are PASS on both routes, from the images that CI built.
7. **24 hours without a fault** on each route: no restart, no lost toilet connection that does not recover, no falling
   free heap.
8. **The update was rehearsed**: v1.38.0 → new version on a broker with old retained messages (tests M1–M5), and back.
9. **Documentation is ready**: update steps per system, changelog with *Breaking*, new MQTT screenshot, the Node-RED
   flow updated in the Flow Library on the same day.

### 3.3 Stop or postpone

- A test marked **R** fails, or a change on the toilet happens on the wrong function or profile.
- User profiles, Bluetooth pairing, Wi-Fi or MQTT settings are lost by the update.
- Going back to v1.38.0 does not work.
- ESPHome changes the topic or discovery layout of `sub_device_topics` in a patch release: repeat M1–M5.

Release at the start of a week in which support is possible, not just before a holiday or an absence.

## 4. Tests

**R** = required for the release. Record per test: PASS / FAIL / N-A, bridge version, ESPHome version, board, toilet
firmware and log. Functions the Sela does not have (dryer, odor extraction, lid, seat heating) are N-A and stay
*supported*, not *validated*, in `support/matrix.yaml`.

### 4.A Node-RED flow (part A, no firmware needed)

| | Test | Expected |
|---|---|---|
| A1 **R** | `nodered/tools/generate.py`; `flow.json` below 300,000 bytes | no error, no warning, no further diff |
| A2 **R** | Import the flow, bridge v1.38.0, press `shower_toggle` and a few other buttons | the toilet reacts, no *not seen on the broker yet* |
| A3 **R** | Read a text sensor (for example the model) | arrives under its own key, not as `unknown/…` |
| A4 **R** | Switch, number, select, time and text: write and read back | value changes on the bridge and comes back |
| A5 **R** | Write a setting of profile 2 | only profile 2 changes; session and other profiles do not |
| A6 | Redeploy, restart Node-RED, restart the broker | states return, commands keep working |
| A7 | Remote control button, short and long | one event, right label |
| A8 **R** | After updating the gist: import from the Flow Library | same as A2 |

### 4.B Build (parts B and C)

`tools/compile_check/compile.sh`, then the CI images.

| | Test | Expected |
|---|---|---|
| B-1 **R** | MQTT and native API, each with and without `HOMEKIT=1` | 4 × GREEN |
| B-2 **R** | Languages `en`, `nl`, `pl` (long names), `ru` and `ar` (no Latin letters), both routes | GREEN |
| B-3 **R** | `examples/atoms3-lite.yaml` with `route: api` and `route: mqtt`, as a user would build it | builds without changes |
| B-4 **R** | `build.yml` by hand on the branch: all boards, routes and languages | all green, image fits the OTA partition |
| B-5 **R** | `esphome config` for all 29 languages on the MQTT route | no shared topics, no new warning |
| B-6 | `sub_device_topics: false` in an own YAML | builds; topics as in v1.38.0 |
| B-7 **R** | Flash and RAM compared with v1.38.0 | no more than 5% less free heap after connecting |

### 4.C Bridge and toilet (both routes)

| | Test | Expected |
|---|---|---|
| C1 **R** | Update over the air from v1.38.0 | starts, keeps Wi-Fi, broker, Noise key, pairings, profiles and consent |
| C2 **R** | Cold start, toilet off and on, Wi-Fi off and on | reconnects by itself |
| C3 **R** | Shower, Lady shower, strength, position, temperature, oscillation; from the controller and from the remote | both sides agree |
| C4 **R** | Orientation light: on/off, color, brightness | works, state follows |
| C5 **R** | Profiles 1–6: write one setting in each, then activate | the right profile changes, nothing else |
| C6 **R** | Recognition with an iPhone and an Android phone; capture a new IRK | right user (uses the AES code of B4) |
| C7 **R** | Remote control stays connected; every key | passed through to the toilet |
| C8 **R** | Physical maintenance, not accepted / hidden / shown / after 60 minutes / after a restart | device and entities only visible when shown (B3) |
| C9 **R** | Web page: groups, `/setup`, `/maintenance`, `/homekit`; switch the language | as in v1.38.0, translated |
| C10 **R** | 24 hours, each route | gate 7 |
| C11 | Physical maintenance functions themselves | only when maintenance is due; not needed for the release |

### 4.D MQTT: separate devices (part C)

| | Test | Expected |
|---|---|---|
| D1 **R** | Empty broker, MQTT Explorer | `<prefix>/<device>/<component>/<entity>/…`; the bridge's own entities without a device |
| D2 **R** | Discovery messages | bridge + toilet, session and 6 profiles as devices, linked to the bridge; maintenance only when shown |
| D3 **R** | Dutch, Polish and Russian firmware | topics readable, device names complete; Russian: English names |
| D4 **R** | A command for the session and the same setting in profiles 1–6 | each reaches only its own target |
| D5 **R** | Own topic prefix, and a prefix with `/` | works, Node-RED included |
| D6 **R** | Broker stopped for 10 minutes; bridge without power | availability goes offline and back for all devices |
| D7 | Two bridges with their own prefix on one broker | no mixing |
| D8 | TLS (`mqtt_tls.yaml`) and user/password | connects |

### 4.E Controllers

| | Route | System | Expected |
|---|---|---|---|
| E1 **R** | MQTT | Home Assistant | separate devices, all entities available, commands work |
| E2 **R** | MQTT | Node-RED | tests A2–A5 with the new topics; keys unchanged |
| E3 **R** | MQTT | openHAB | discovery finds the devices, read and write |
| E4 **R** | MQTT | Domoticz | discovery finds the devices, read and write |
| N1 **R** | Native API | Home Assistant | entity ids and history kept after the update |
| N2 **R** | Native API | Home Assistant, `relation: via` and `child` side by side | choose one for #7; no duplicate or empty devices |
| N3 **R** | Native API | Russian or Arabic firmware, update from v1.38.0 | entities kept, names translated (B5) |
| N4 **R** | Native API | ioBroker adapter | all states, read and write, no object changes |
| N5 | Native API | Homey app | flow cards and pairing work |
| H1 **R** | Apple Home | existing pairing after the update | keeps working |
| H2 **R** | Apple Home | remove and pair again, next to the native API route and next to MQTT | succeeds (needs ESPHome's own libsodium, so use a CI image) |

If openHAB or Domoticz is not available for a test, ask a field tester; without a result, say in the release notes that
it was not tested.

### 4.F Update and way back

| | Test | Expected |
|---|---|---|
| M1 **R** | Broker with v1.38.0 messages → update, change nothing else | new devices appear; note exactly what stays behind |
| M2 **R** | Follow the update steps in the documentation literally, per system | no leftovers, also after restarting the broker and the controller |
| M3 **R** | Node-RED: old retained and new messages together | commands go to the new topics |
| M4 **R** | Back to v1.38.0 | works; note the cleaning up that is needed |
| M5 **R** | Update through the web installer without erasing, and over the air | same result |

## 5. After the release

- Install from the web installer once, on a clean board and on an existing one.
- Update the Flow Library and check the import (A8).
- Add validation records to `support/matrix.yaml`, only for what was tested.
- Watch issues and discussions for a week. Withdraw the installer images (build the previous tag again) if settings are
  lost, the toilet does something that was not asked, or bridges do not come back after the update.
- Close #6 and #7; open a follow-up for ESP-IDF 6 if 5.5.6 was kept.
