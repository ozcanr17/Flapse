"""Generate deterministic misframing and audit the decoded videos separately.

Uses OpenCV's local feature matches only to identify where an annotated
point from the *same* photo lands in a rendered still. Nothing from this
audit feeds the app's matcher. Run with opencv-python-headless and ffmpeg.
"""
import argparse
import json
import math
import subprocess
from pathlib import Path

import cv2
import numpy as np

TICK = 6  # 5 stills/s in a 30 fps video
SIZE = 480
SCENE_POINTS = {
    # Rim centre, wall-ceiling corner, and straight top paper edge respectively.
    "plant": [[(.416, .510)], [(.548, .421)], [(.542, .565)]],
    "interior_decor": [[(.349, .231)], [(.722, .126)], [(.449, .337)]],
    "other": [[(.08, .135), (.933, .139)], [(.055, .161), (.761, .105)], [(.031, .308), (.703, .123)]],
}
VARIANTS = [
    (1.0, 0, 0, 0, 1, 0),
    (1.12, -.062, .043, -8, .89, 4),
    (0.93, .081, -.063, 9, 1.09, -4),
    (1.21, .098, .048, 12, .96, -9),
]
EXTRAS = [
    {"id": "pet-dog", "board": "pets", "row": 1, "category": "pet"},
    {"id": "pet-ambiguity", "board": "pets", "row": 2, "category": "pet"},
    {"id": "baby-mixed", "board": "baby-with-parents", "row": 0, "category": "baby"},
]


def draw_variant(tile, variant, view, perspective):
    scale, tx, ty, roll, gain, bias = VARIANTS[variant]
    direction = (-1 if view % 2 else 1)
    matrix = np.eye(3)
    matrix[:2] = cv2.getRotationMatrix2D(((SIZE - 1) / 2,) * 2, direction * roll, scale)
    matrix[:2, 2] += (tx * SIZE * direction, ty * SIZE)
    if perspective and variant:
        source = np.float32([[0, 0], [SIZE - 1, 0], [SIZE - 1, SIZE - 1], [0, SIZE - 1]])
        target = source + np.float32([[7, 8], [-6, -5], [12, -2], [-7, 5]]) * direction
        matrix = cv2.getPerspectiveTransform(source, target) @ matrix
    image = cv2.warpPerspective(tile, matrix, (SIZE, SIZE), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    output = np.clip(image.astype(np.float32) * gain + bias, 0, 255).astype(np.uint8)
    return output, matrix


def prepare(manifest, boards, destination):
    if destination.exists():
        raise ValueError(f"Choose a fresh destination: {destination}")
    destination.mkdir(parents=True)
    cases = json.loads(manifest.read_text()) + EXTRAS
    for case in cases:
        folder = destination / case["id"]
        folder.mkdir()
        case["category"] = case.get("category", case["id"])
        board = cv2.imread(str(boards / (case["board"] + ".png")))
        if board is None:
            raise ValueError(f"Missing board: {case['board']}")
        height, width = np.array(board.shape[:2]) // 3
        layouts = [(case["row"], col, v) for col in range(3) for v in range(4)]
        if case["id"] == "baby-mixed":
            layouts = [(i // 3, i % 3, 0) for i in range(9)] + [(0, 2, 1), (1, 0, 2), (2, 0, 3)]
        case["frames"] = []
        for index, (row, col, variant) in enumerate(layouts):
            tile = board[height * row + 3:height * (row + 1) - 3, width * col + 3:width * (col + 1) - 3]
            tile = cv2.resize(tile, (SIZE, SIZE), interpolation=cv2.INTER_CUBIC)
            image, matrix = draw_variant(tile, variant, col, case["id"] in ("interior_decor", "other"))
            file = f"{index:02d}.jpg"
            if not cv2.imwrite(str(folder / file), image, [cv2.IMWRITE_JPEG_QUALITY, 95]):
                raise ValueError(f"Cannot write {folder / file}")
            spec = {"file": file, "view": row * 3 + col, "variant": variant}
            if case["id"] in SCENE_POINTS:
                points = np.float32(SCENE_POINTS[case["id"]][col]) * SIZE
                if len(points) == 2:
                    # Measure the visible middle of the edge, even if a true
                    # corner has been cropped outside the original frame.
                    start, end = points
                    points = np.array([start * .76 + end * .24, start * .24 + end * .76])
                spec["points"] = (cv2.perspectiveTransform(points[None, ...], matrix)[0] / SIZE).tolist()
            if case["id"] == "baby-mixed":
                baby_tiles = {1: (.23, .32), 2: (.715, .54), 3: (.328, .626),
                              4: (.541, .673), 7: (.80, .446), 8: (.146, .588)}
                if spec["view"] in baby_tiles:
                    point = np.float32([[baby_tiles[spec["view"]]]]) * SIZE
                    spec["points"] = (cv2.perspectiveTransform(point, matrix)[0] / SIZE).tolist()
                else:
                    spec["targetAbsent"] = True
            case["frames"].append(spec)
    # This category stores video clips, not aligned stills. Twelve independently
    # identifiable photographic clips with actual pan/zoom motion.
    folder = destination / "video"
    folder.mkdir()
    for index, case in enumerate(cases[:12]):
        inp = destination / case["id"] / case["frames"][index]["file"]
        outfile = folder / f"{index:02d}.mp4"
        subprocess.run([
            "ffmpeg", "-loglevel", "error", "-i", str(inp), "-frames:v", "12", "-filter_threads", "1", "-vf",
            "zoompan=z='1.05+0.009*on':x='20+2*on':y='18+on':d=12:s=480x480:fps=30,"
            "scale=in_range=full:out_range=limited:out_color_matrix=bt709,format=yuv420p",
            "-c:v", "libx264", "-threads", "1", "-pix_fmt", "yuv420p",
            "-color_range", "tv", "-colorspace", "bt709", "-color_trc", "bt709",
            "-color_primaries", "bt709", str(outfile),
        ], check=True)
    (destination / "cases.json").write_text(json.dumps(cases, indent=2) + "\n")


def decoded(path):
    process = subprocess.run([
        "ffmpeg", "-loglevel", "error", "-threads", "1", "-i", str(path), "-map", "0:v:0",
        "-threads", "1", "-f", "rawvideo", "-pix_fmt", "gray", "-"
    ], check=True, capture_output=True)
    return np.frombuffer(process.stdout, dtype=np.uint8).reshape(-1, SIZE, SIZE)


def locate(source, rendered, points):
    sift = cv2.SIFT_create(nfeatures=1200)
    a, desc_a = sift.detectAndCompute(source, None)
    b, desc_b = sift.detectAndCompute(rendered, None)
    if desc_a is None or desc_b is None or len(desc_b) < 2:
        return None
    candidates = cv2.BFMatcher().knnMatch(desc_a, desc_b, k=2)
    valid = [x for x, y in candidates if x.distance < y.distance * .72]
    if len(valid) < 12:
        return None
    origin = np.float32([a[m.queryIdx].pt for m in valid])
    target = np.float32([b[m.trainIdx].pt for m in valid])
    transformation, inliers = cv2.findHomography(origin, target, cv2.RANSAC, 2.5)
    if transformation is None or int(inliers.sum()) < 12 or float(inliers.mean()) < 0.5:
        return None
    result = cv2.perspectiveTransform(np.float32([points]) * SIZE, transformation)[0] / SIZE
    # An extrapolation into a cropped or blurred filler region is not a detection.
    return result if np.all((result >= 0.0) & (result <= 1.0)) else None


def scene_stat(kind, points):
    if not points:
        return None
    if kind == "plant":
        values = np.float64([point[0, 0] for point in points])
        return float(np.abs(values - values.mean()).mean())
    if kind == "other":
        return math.degrees(np.mean([abs(np.arctan2(*(p[1] - p[0])[::-1])) for p in points]))
    values = np.float64([point[0] for point in points])
    return float(np.linalg.norm(values - values.mean(axis=0), axis=1).mean())


def measure(fixtures, outputs):
    result = {}
    for case in json.loads((fixtures / "cases.json").read_text()):
        name = case["id"]
        if name not in {*SCENE_POINTS, "baby-mixed", "pet-ambiguity"}:
            continue
        off = decoded(outputs / (name + "-off.mp4"))
        on = decoded(outputs / (name + "-on.mp4"))
        paired = []
        absent_errors = []
        for index, frame in enumerate(case["frames"]):
            tick = index * TICK + 2
            if frame.get("targetAbsent", name == "pet-ambiguity"):
                absent_errors.append(float(cv2.absdiff(off[tick], on[tick]).mean()))
            if "points" not in frame:
                continue
            image = cv2.imread(str(fixtures / name / frame["file"]), cv2.IMREAD_GRAYSCALE)
            a = locate(image, off[tick], frame["points"])
            b = locate(image, on[tick], frame["points"])
            if a is not None and b is not None:
                paired.append((index, a, b))
        result[name] = {
            "paired": len(paired), "comparedIndices": [p[0] for p in paired],
            "off": scene_stat(name, [p[1] for p in paired]), "on": scene_stat(name, [p[2] for p in paired]),
            "untargetedLumaDifference": absent_errors,
        }
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    p = modes.add_parser("prepare")
    for name in ("manifest", "boards", "destination"):
        p.add_argument(name, type=Path)
    m = modes.add_parser("measure")
    for name in ("fixtures", "outputs"):
        m.add_argument(name, type=Path)
    args = parser.parse_args()
    if args.mode == "prepare":
        prepare(args.manifest, args.boards, args.destination)
    else:
        measure(args.fixtures, args.outputs)
