"""Lifecycle tests. No actual Qt settings, sound, pairing or D-Bus changes."""
import json
import threading
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch

from pi_controls import PiControls


class Preferences(unittest.TestCase):
    def setUp(self):
        self.stub = SimpleNamespace(_closing=False, _handoff=threading.Lock(), finished=Mock(),
                                    _collect=Mock(), previous="")

    def test_device_probe_finishing_after_window_close(self):
        waiting, release = threading.Event(), threading.Event()
        def pending(*args):
            waiting.set()
            release.wait(1)
            return {"audio": []}
        self.stub._collect.side_effect = pending
        with patch("pi_controls.QSettings", side_effect=AssertionError("GUI only")):
            worker = threading.Thread(target=PiControls.worker, args=(self.stub, "poll", "", "", {}))
            worker.start()
            try:
                self.assertTrue(waiting.wait(1))
                with self.stub._handoff:
                    self.stub._closing = True
            finally:
                release.set()
                worker.join(2)
            self.assertFalse(worker.is_alive())
            self.stub.finished.emit.assert_not_called()

    def test_only_changed_settings_travel_to_gui(self):
        def connected(op, key, secret, prefs):
            prefs["speaker"] = key
            prefs.pop("output", None)
            return {"audio": []}
        self.stub._collect.side_effect = connected
        original = {"output": "old", "sinkVolume/other": 21}
        with patch("pi_controls.QSettings", side_effect=AssertionError("GUI only")):
            PiControls.worker(self.stub, "connect", "new", "", original)
        self.assertEqual(original, {"output": "old", "sinkVolume/other": 21})
        self.stub.finished.emit.assert_called_once_with({"audio": [],
            "_audio_changes": {"output": None, "speaker": "new"}})

    def test_gui_apply_and_late_signals(self):
        s = self.stub
        s.prefs, s.changed, s.queued, s.state = Mock(), Mock(), [], {"brightness": 44}
        PiControls.complete(s, {"_audio_changes": {"speaker": "new", "output": None}})
        s.prefs.setValue.assert_called_once_with("speaker", "new")
        s.prefs.remove.assert_called_once_with("output")
        self.assertEqual(s.state, {"brightness": 44, "busy": False})
        s._closing = True
        PiControls.complete(s, {"_audio_changes": {"speaker": "obsolete"}})
        s.prefs.setValue.assert_called_once_with("speaker", "new")

    def test_profile_change_restores_per_speaker_volume_once(self):
        base = "bluez_output.AA_BB_CC_DD_EE_FF"
        name = base + ".2"
        prefs = {"sinkVolume/" + base[13:]: "21"}
        levels = []
        def pactl(*args):
            if args[1] == "-f":
                return json.dumps([{"name": name, "description": "Speaker",
                                    "volume": {"mono": {"value": 13762}}}])
            if args[1] == "get-default-sink":
                return name
            levels.append(args)
        with patch("pi_controls.run", side_effect=pactl):
            for _ in range(2):
                output = PiControls.output(self.stub, prefs)
                self.assertTrue(output[0]["active"])
                self.assertEqual(output[0]["volume"], 21)
        self.assertEqual(levels, [("pactl", "set-sink-volume", name, "21%")])

    def test_incomplete_sink_does_not_stop_polling(self):
        s = self.stub
        s._collect.side_effect = lambda *args: PiControls._collect(s, *args)
        s.output = lambda *args: PiControls.output(s, *args)
        sinks = json.dumps([{"name": "gone", "description": "Gone", "volume": {}}])
        with patch("pi_controls.run", side_effect=[sinks, "gone"]):
            PiControls.worker(s, "audio_refresh", "", "", {})
        s.finished.emit.assert_called_once_with({"audio": []})


if __name__ == "__main__":
    unittest.main()

class PhoneRouting(unittest.TestCase):
    def test_phone_does_not_replace_speaker(self):
        phone = 'AA:00:00:00:00:01'
        speaker = 'AA:00:00:00:00:02'
        sink = 'bluez_output.' + speaker.replace(':','_') + '.1'
        stub = SimpleNamespace(_closing=True)
        for op in ('connect','disconnect'):
            prefs = dict(speaker=speaker, output=sink)
            with patch('pi_controls.devices',return_value={phone:'iPhone',speaker:'ThinkPlus'}), patch('pi_controls.run',return_value=sink), patch('pi_controls.time.sleep'):
                self.assertEqual(PiControls._collect(stub,op,phone,'',prefs),{})
                self.assertEqual(prefs,dict(speaker=speaker,output=sink))
