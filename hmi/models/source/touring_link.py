"""Touring spoiler display linkage. Dimensions in mm, fitted to the HMI mesh."""

import build123d as bd
from pathlib import Path
import sys


def touring_link():
    travel_arm = 140
    profile = bd.SlotCenterToCenter(travel_arm, 20)
    for x in (-travel_arm / 2, travel_arm / 2):
        profile -= bd.Pos(x, 0) * bd.Circle(4)
    plate = bd.extrude(profile, amount=3, both=True)
    plate = bd.Rot(0, 0, -90) * bd.Rot(90, 0, 0) * bd.Pos(travel_arm / 2, 0, 0) * plate
    plate.label = "Touring spoiler lift arm"
    plate.color = bd.Color(0.25, 0.28, 0.32)
    return plate


if __name__ == "__main__":
    if "--export" in sys.argv:
        target = Path(__file__).resolve().parents[1] / "porsche" / "touring-link.glb"
        part = touring_link()
        assert part.is_valid and len(part.solids()) == 1
        assert bd.export_gltf(bd.Compound(children=[part]), str(target), binary=True,
                              linear_deflection=0.15, angular_deflection=0.3)
    else:
        from cad import model
        model(touring_link)()
