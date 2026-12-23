"""Rebuild the shared animated WebP from the logo (requires rsvg-convert and Pillow)."""

from copy import deepcopy
from io import BytesIO
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET

from PIL import Image


brand = Path(__file__).resolve().parents[1] / "mobile/assets/brand"
ET.register_namespace("", "http://www.w3.org/2000/svg")
logo = ET.parse(brand / "mark.svg").getroot()
logo.set("viewBox", "-6 -6 112 112")  # Make room for the outgoing wave.
frames = []


def eased(t, start, end):
    u = min(1, max(0, (t - start) / (end - start)))
    return u * u * (3 - 2 * u)


for i in range(40):
    t = i / 40
    frame = deepcopy(logo)
    _, body, leg, arc, dot = frame

    # Wind up on the downbeat, kick out, then settle back into the original R.
    press = eased(t, 0, .14) - eased(t, .14, .24)
    kick = eased(t, .14, .24) - eased(t, .24, .48)
    rebound = eased(t, .32, .45) - eased(t, .45, .60)
    sx = 1 + .045 * press - .025 * kick
    sy = 1 - .10 * press + .055 * kick - .012 * rebound
    bounce = f"translate(48 86) scale({sx} {sy}) translate(-48 -86)"
    body.set("transform", bounce)
    leg.set("transform", f"{bounce} rotate({7 * press - 11 * kick + 2 * rebound} 49 57)")

    for start in (.15, .30):
        wave = eased(t, start, start + .46)
        if 0 < wave < 1:
            echo = deepcopy(arc)
            echo.set("transform", f"translate({13 * wave} {-5 * wave})")
            echo.set("stroke-width", str(3.4 - 1.6 * wave))
            echo.set("opacity", str(.70 * (1 - wave)))
            frame.insert(1, echo)

    arc.set("transform", f"translate({2.5 * kick} {-2 * kick})")
    dot.set("transform", f"translate(88 60) scale({1 + .42 * kick}) translate(-88 -60)")
    png = subprocess.run(
        ["rsvg-convert", "--width", "320", "--height", "320"],
        input=ET.tostring(frame), capture_output=True, check=True,
    ).stdout
    frames.append(Image.open(BytesIO(png)).convert("RGBA"))

encoded = BytesIO()
frames[0].save(
    encoded, format="WEBP", save_all=True, append_images=frames[1:],
    duration=30, loop=0, quality=82, method=4,
)
(brand / "loading.webp").write_bytes(encoded.getvalue())
