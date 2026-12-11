from pathlib import Path
import io
import json
import re
import wave

VOICE_DIR = Path(__file__).resolve().parent / "sounds" / "vi"
ROADS = json.loads((VOICE_DIR / "roads.json").read_text(encoding="utf-8"))
# QtLocation QGeoManeuver.InstructionDirection, in enum order.
DIRECTIONS = ("fork", "straight", "keep_right", "slight_right", "right",
              "sharp_right", "uturn", "uturn", "sharp_left", "left",
              "slight_left", "keep_left")


def prompts(direction, meters, instruction):
    """Select local prompts. Never send route or GPS data to a speech service."""
    text = instruction.strip().casefold()
    action = DIRECTIONS[direction] if 0 <= direction < len(DIRECTIONS) else "fork"
    if re.search(r"\b(arrive|arrived|destination)\b", text):
        return ["arrived" if meters <= 12 else "near"]
    if "roundabout" in text or "rotary" in text:
        number = re.search(r"\b([1-6])(?:st|nd|rd|th)? exit", text)
        action = "exit_" + number[1] if number else (
            "exit" if text.startswith(("leave", "exit")) else "roundabout")
    elif re.search(r"\bu[- ]?turn\b", text):
        action = "uturn"
    elif text.startswith("merge"):
        action = "merge"
    elif text.startswith(("keep", "stay", "bear")) and re.search(r"\b(right|left)\b", text):
        action = "keep_" + re.search(r"\b(right|left)\b", text)[1]
    elif text.startswith(("turn right", "turn left")):
        action = text.split()[1]
    elif "ramp" in text and direction in (0, 1):
        action = "ramp"
    if action in ("left", "right") and meters > 0:
        road = text.partition(" onto ")[2].strip(" .")
        for i, name in enumerate(ROADS):
            if road and road in (name.casefold(), name.casefold().removeprefix("đường ")):
                action += f"_{i}"
                break
    if meters <= 0:
        return [action]
    unit = 50 if meters > 200 else 10
    distance = max(20, min(500, ((meters + unit // 2) // unit) * unit))
    return [str(distance), action]


def audio(keys):
    """Join PCM before playback to keep media ducked through the whole instruction."""
    data = io.BytesIO()
    with wave.open(data, "wb") as dest:
        dest.setparams((1, 2, 24000, 0, "NONE", "not compressed"))
        for key in keys:
            with wave.open(str(VOICE_DIR / (key + ".wav")), "rb") as src:
                dest.writeframes(src.readframes(src.getnframes()))
    return data.getvalue()
