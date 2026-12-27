# Mốc tái dựng năm 2026

| STT | Ngày | Thay đổi | Nguồn đối chiếu |
|---|---|---|---|
| 1 | 26/10 | docs: record hardware selection and bench scope | shopping-20261026 |
| 2 | 27/10 | hardware: add UIT display enclosure variants | vcu-case/uit/STL |
| 3 | 08/11 | docs: document two-node CAN architecture | midterm-final-20261108 |
| 4 | 08/11 | firmware: add STM32 GPIO blink bring-up | stm32-blink-test |
| 5 | 21/11 | prototype: document first touchscreen HMI | ce437-hmi-preview |
| 6 | 21/11 | prototype: show gauge startup and cockpit layout | ce437-porsche-hmi |
| 7 | 21/11 | prototype: demonstrate vehicle 3D views and alerts | ce437-vehicle-3d, ce437-alert-animation |
| 8 | 28/11 | firmware: transmit test frames over CAN | can_test.c |
| 9 | 28/11 | test: document CAN loss and recovery | ce437-live-can, can-lost, can-restored |
| 10 | 29/11 | firmware: map ADC input to simulated speed and lamps | lamp-pot.c |
| 11 | 30/11 | firmware: scan keypad and test hazard input | bench-inputs.c, bench-s1-hazard.elf |
| 12 | 30/11 | firmware: read DHT11 climate samples | lamp-pot-dht.c, dht11-read.h |
| 13 | 30/11 | firmware: add bench diagnostics | lamp-pot-diagnostics.c |
| 14 | 01/12 | hmi: restore Qt dashboard and vehicle state bindings | ce437-latest.tar.gz, MainV2.qml |
| 15 | 01/12 | feat: render gauge and 3D vehicle states | SpeedGauge.qml, VehicleScene.qml |
| 16 | 01/12 | feat: add route view and turn cues | DriveMap.qml, TurnCue.qml |
| 17 | 01/12 | feat: add media transport and volume controls | MediaTransport.qml, MediaVolume.qml |
| 18 | 01/12 | feat: integrate Theater home and browser | TheaterHome.qml, TheaterBrowser.qml |
| 19 | 01/12 | feat: expose display and device settings | EditionSettings.qml |
| 20 | 11/12 | feat: add compact dashboard media controls | CE437-Dashboard-Island.mp4 |
| 21 | 11/12 | feat: integrate Theater back navigation | CE437-Island-Back.mp4 |
| 22 | 11/12 | feat: show incoming calls over media | CE437-Island-Media-Calls.mp4 |
| 23 | 11/12 | feat: keep VOV controls visible during guidance | CE437-VOV-Dashboard-Turn.mp4 |
| 24 | 12/12 | feat: show destination weather forecast | Weather-V2, CE437-Weather-15s.mp4 |
| 25 | 12/12 | feat: visualize music spectrum | MusicSpectrum.qml |
| 26 | 12/12 | perf: tune startup and dashboard transitions | V2-Startup-20261212, Pi-Perf-1212 |
| 27 | 13/12 | fix: guard stale CAN frames and drain bursts | can_feed.py |
| 28 | 13/12 | feat: monitor Bluetooth phone audio | ce437_phone_audio.py |
| 29 | 13/12 | feat: refine Theater trailers and browser controls | TheaterTrailers.qml, TheaterBrowser.qml |
| 30 | 21/12 | feat: support UART GPS and phone NMEA over UDP | GPS-backup, gps_inputs.py |
| 31 | 21/12 | feat: select GPS source in Settings | EditionSettings.qml, phone.png |
| 32 | 22/12 | docs: document PB7 keypad wiring and lamp connections | Wiring/keypad-b7.svg, led-ce437.svg |
| 33 | 22/12 | docs: index physical bench demonstrations | Demo22/VID_20261222_*.mp4 |
| 34 | 23/12 | fix: refine iPhone call notifications and audio routing | ce437_ancs.py, pi_controls.py |
| 35 | 23/12 | docs: index Pi screen captures and simulated route demo | PiSolo23/Ban2 |
| 36 | 25/12 | docs: add final presentation and demo references | final-20261225 |
| 37 | 26/12 | test: record independent HMI audit findings | audit-20261226 |
| 38 | 27/12 | fix: stop Theater on transient gear changes and stop radio on power-off | trial, app.py + Main.qml |
| 39 | 27/12 | fix: guard reverse mode and close stale file dialogs | trial-dot-v2, Main.qml |
| 40 | 27/12 | fix: preserve call focus during PipeWire outages | trial-dot-v2, ce437_phone_audio.py |
| 41 | 27/12 | fix: order Spotify writes and verify saved receiver | trial-dot-v2, spotify.html |
| 42 | 27/12 | fix: serialize manual pause and discard superseded song requests | trial-dot-v3, spotify.html |
| 43 | 27/12 | fix: bound token refresh and allow explicit retries | trial-dot-v3, spotify.html |
| 44 | 27/12 | test: cover Spotify focus, device selection and timeouts | dot_review/v3_independent |
