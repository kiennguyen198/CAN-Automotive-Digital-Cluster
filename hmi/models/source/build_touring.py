"""Build the V2 Touring deck from the project's original GT3. Requires NumPy."""

import base64
from collections import defaultdict
from copy import deepcopy
import json
from pathlib import Path
import struct

import numpy as np


DIRECTORY = Path(__file__).resolve().parents[1] / "porsche"
PIVOT = np.array([0, 0.858, -2.00], dtype="<f4")
DTYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def components(points, faces):
    """Find shells across material UV seams, keeping original face order."""
    _, welded = np.unique(points.round(5), axis=0, return_inverse=True)
    welded = welded.reshape(-1)
    parents = np.arange(welded.max() + 1)

    def root(vertex):
        while parents[vertex] != vertex:
            parents[vertex] = parents[parents[vertex]]
            vertex = parents[vertex]
        return vertex

    for a, b, c in welded[faces]:
        base = root(a)
        parents[root(b)] = base
        parents[root(c)] = base
    shells = defaultdict(list)
    for index, start in enumerate(welded[faces[:, 0]]):
        shells[root(start)].append(index)
    return list(shells.values())


class Buffer:
    def __init__(self, document):
        self.doc = document
        self.index = len(document["buffers"])
        self.data = bytearray()

    def view(self, data):
        self.data.extend(b"\0" * (-len(self.data) % 4))
        views = self.doc["bufferViews"]
        views.append(dict(buffer=self.index, byteOffset=len(self.data), byteLength=len(data)))
        self.data.extend(data)
        return len(views) - 1

    def accessor(self, values, kind, normalized=False):
        array = np.ascontiguousarray(values)
        component = next(k for k, v in DTYPES.items() if np.dtype(v) == array.dtype)
        entry = dict(bufferView=self.view(array.tobytes()), componentType=component,
                     count=len(array), type=kind)
        if kind == "VEC3" or kind == "SCALAR":
            entry.update(min=array.min(axis=0).reshape(-1).tolist(),
                         max=array.max(axis=0).reshape(-1).tolist())
        if normalized:
            entry["normalized"] = True
        self.doc["accessors"].append(entry)
        return len(self.doc["accessors"]) - 1


def write_glb(target, doc, binary):
    doc["buffers"].append({"byteLength": len(binary)})
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    binary += b"\0" * (-len(binary) % 4)
    target.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(binary))
                       + struct.pack("<I4s", len(header), b"JSON") + header
                       + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def build():
    doc = json.loads((DIRECTORY / "body-v2.gltf").read_text("utf-8"))
    buffers = []
    for entry in doc["buffers"]:
        uri = entry["uri"]
        buffers.append(base64.b64decode(uri.split(",")[1]) if uri.startswith("data:")
                       else (DIRECTORY / uri).read_bytes())

    def read(index):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        dtype = np.dtype(DTYPES[a["componentType"]])
        width = WIDTHS[a["type"]]
        return np.ndarray((a["count"], width), dtype, buffer=buffers[v["buffer"]],
                          offset=v.get("byteOffset", 0) + a.get("byteOffset", 0),
                          strides=(v.get("byteStride", width * dtype.itemsize), dtype.itemsize))

    fixed = Buffer(doc)
    moving = dict(asset={"version": "2.0"}, scene=0, scenes=[{"nodes": [0]}],
                  nodes=[{"mesh": 0}], meshes=[{"name": "Touring rear deck", "primitives": []}],
                  accessors=[], bufferViews=[], buffers=[], materials=[], textures=[], images=[],
                  samplers=doc.get("samplers", []))
    flap = Buffer(moving)
    texture_map = {}

    def copy_texture(info):
        index = info["index"]
        if index not in texture_map:
            texture = deepcopy(doc["textures"][index])
            img = deepcopy(doc["images"][texture["source"]])
            view = doc["bufferViews"][img["bufferView"]]
            start = view.get("byteOffset", 0)
            img["bufferView"] = flap.view(buffers[view["buffer"]][start:start + view["byteLength"]])
            texture["source"] = len(moving["images"])
            moving["images"].append(img)
            texture_map[index] = len(moving["textures"])
            moving["textures"].append(texture)
        info["index"] = texture_map[index]

    def add_flap_piece(primitive, selected, is_deck):
        used, order = np.unique(selected, return_inverse=True)
        indices = order.reshape(-1, 1).astype("<u2")
        attrs = {}
        for name, index in primitive["attributes"].items():
            a = doc["accessors"][index]
            values = read(index)[used]
            if name == "POSITION":
                values = values - PIVOT
            attrs[name] = flap.accessor(values, a["type"], a.get("normalized", False))
        mat = deepcopy(doc["materials"][primitive["material"]])
        for props in (mat, mat["pbrMetallicRoughness"]):
            for key, value in props.items():
                if key.endswith("Texture"):
                    copy_texture(value)
        material_index = len(moving["materials"])
        moving["materials"].append(mat)
        moving["meshes"][0]["primitives"].append(dict(attributes=attrs, material=material_index,
                                                      indices=flap.accessor(indices, "SCALAR")))
        if is_deck:
            # The closed panel covers a dark well. Keep its rim inside the body cutline.
            pos = read(primitive["attributes"]["POSITION"])[used].copy()
            pos[:, 0] *= 0.988
            pos[:, 1] -= 0.033
            pos[:, 2] = PIVOT[2] + (pos[:, 2] - PIVOT[2]) * 0.965
            well = dict(attributes=dict(POSITION=fixed.accessor(pos, "VEC3"),
                                        NORMAL=fixed.accessor(read(primitive["attributes"]["NORMAL"])[used], "VEC3")),
                        indices=fixed.accessor(indices, "SCALAR"), material=len(doc["materials"]))
            doc["materials"].append(dict(name="Spoiler cassette", doubleSided=True,
                                        pbrMetallicRoughness=dict(baseColorFactor=[0.055, 0.063, 0.072, 1],
                                                                  metallicFactor=0.26, roughnessFactor=0.55)))
            doc["nodes"].append(dict(mesh=len(doc["meshes"])))
            doc["meshes"].append(dict(name="Spoiler cassette", primitives=[well]))
            doc["scenes"][0]["nodes"].append(len(doc["nodes"]) - 1)

    # Mesh and shell IDs belong to this project's 2022 GT3, ordered by original face index.
    remove_shells = {(3, 0): [0], (6, 0): range(107, 115), (13, 0): [36, 37]}
    for (mesh, slot), discarded in remove_shells.items():
        p = doc["meshes"][mesh]["primitives"][slot]
        faces = read(p["indices"]).reshape(-1, 3)
        shells = components(read(p["attributes"]["POSITION"]), faces)
        if mesh == 13:
            assert len(shells[36]) == 1412 and len(shells[37]) == 1722
            add_flap_piece(p, faces[shells[36]], True)
        if mesh == 3:
            assert len(shells[0]) == 116
            add_flap_piece(p, faces[shells[0]], False)
        keep = np.ones(len(faces), dtype=bool)
        for shell in discarded:
            keep[shells[shell]] = False
        p["indices"] = fixed.accessor(faces[keep].reshape(-1, 1), "SCALAR")
    for mesh, discard in ((6, {1}), (13, {1, 3, 5})):
        primitives = doc["meshes"][mesh]["primitives"]
        doc["meshes"][mesh]["primitives"] = [p for i, p in enumerate(primitives) if i not in discard]
    scene = doc["scenes"][0]
    scene["nodes"] = [i for i in scene["nodes"] if doc["nodes"][i].get("mesh") not in (10, 19)]
    doc["buffers"].append(dict(byteLength=len(fixed.data), uri="touring-body.bin"))
    (DIRECTORY / "touring-body.bin").write_bytes(fixed.data)
    (DIRECTORY / "body-touring.gltf").write_text(json.dumps(doc, separators=(",", ":")), encoding="utf-8")
    write_glb(DIRECTORY / "touring-deck.glb", moving, flap.data)


if __name__ == "__main__":
    build()
