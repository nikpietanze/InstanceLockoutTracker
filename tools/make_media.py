#!/usr/bin/env python3
"""Draws Instance Lockout Tracker's textures into Media/ as 32-bit TGAs.

Every texture is drawn at 4x and scaled down, so edges are smooth. Shapes the
addon tints in game (rings, ticks, skulls, pips) are white; the portal swirl
and the minimap icons keep their own colors. Run from the repo root:

    python3 tools/make_media.py

Needs Pillow. The TGAs are committed, so you only run this to change the art.
"""
import math
import os
import struct

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media")
SS = 4  # Supersampling factor.


def save_tga(img, name):
	"""Uncompressed 32-bit TGA, top-left origin, like PoisonSlot's."""
	img = img.convert("RGBA")
	w, h = img.size
	header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
	r, g, b, a = img.split()
	data = Image.merge("RGBA", (b, g, r, a)).tobytes()
	with open(os.path.join(OUT, name + ".tga"), "wb") as f:
		f.write(header + data)


def canvas(size):
	w, h = size if isinstance(size, tuple) else (size, size)
	return Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))


def shrink(img, size):
	w, h = size if isinstance(size, tuple) else (size, size)
	return img.resize((w, h), Image.LANCZOS)


WHITE = (255, 255, 255, 255)


def ring(size=64, radius=27, width=5):
	"""A white ring: the portal socket rim and the cooldown swipe."""
	img = canvas(size)
	d = ImageDraw.Draw(img)
	c = size * SS / 2
	r, w = radius * SS, width * SS
	d.ellipse((c - r, c - r, c + r, c + r), outline=WHITE, width=w)
	return shrink(img, size)


def disc(size=64, radius=30):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	c = size * SS / 2
	r = radius * SS
	d.ellipse((c - r, c - r, c + r, c + r), fill=WHITE)
	return shrink(img, size)


def glow(size=64):
	"""A soft white radial glow."""
	img = Image.new("RGBA", (size, size))
	c = (size - 1) / 2
	px = img.load()
	for y in range(size):
		for x in range(size):
			t = min(1, math.hypot(x - c, y - c) / (size / 2))
			a = int(255 * (1 - t) ** 2.2)
			px[x, y] = (255, 255, 255, a)
	return img


def swirl(size=128):
	"""The portal: a violet-blue spiral with a bright core, round alpha."""
	n = size * 2
	img = Image.new("RGBA", (n, n))
	px = img.load()
	c = (n - 1) / 2
	deep = (34, 22, 96)
	mid = (108, 80, 230)
	pale = (160, 220, 255)
	for y in range(n):
		for x in range(n):
			dx, dy = x - c, y - c
			r = math.hypot(dx, dy) / (n / 2)
			if r > 1:
				continue
			a = math.atan2(dy, dx)
			# Three spiral arms winding toward the center.
			arm = (math.sin(3 * a + 9 * r) + 1) / 2
			arm = arm ** 1.6
			t = arm * (1 - r * 0.55)
			col = [deep[i] + (mid[i] - deep[i]) * min(1, t * 1.6) for i in range(3)]
			if t > 0.55:
				k = (t - 0.55) / 0.45
				col = [col[i] + (pale[i] - col[i]) * k for i in range(3)]
			# Bright core.
			core = max(0, 1 - r / 0.32) ** 1.5
			col = [col[i] + (245 - col[i]) * core for i in range(3)]
			alpha = 255 * min(1, (1 - r) / 0.12) if r > 0.88 else 255
			px[x, y] = (int(col[0]), int(col[1]), int(col[2]), int(alpha))
	return img.resize((size, size), Image.LANCZOS)


def slate(size=64, light=3.0):
	"""Portals' stone: the mockup's fine diagonal grain, as a seamless tile.

	CSS drew it as repeating-linear-gradient(115deg, white 0 3px, clear 3px
	9px). Here the gradient runs along (2, 1), within 2 degrees of 115, and
	whole periods fit the tile both ways, so it repeats without a seam. The
	bands are opaque white: the addon sets their strength with vertex alpha,
	which blends more finely than an 8-bit alpha this faint could.
	"""
	n = size * SS
	period = n / 3  # In (2x + y) units, so n and 2n are whole periods: 9.5px apart.
	band = light * SS * math.sqrt(5)
	img = Image.new("RGBA", (n, n))
	px = img.load()
	for y in range(n):
		for x in range(n):
			if (2 * x + y) % period < band:
				px[x, y] = WHITE
	return img.resize((size, size), Image.BOX)


def shadow(size=256, reach=60, blur=20):
	"""A soft drop shadow: a white square blurred like CSS box-shadow's 40px.

	CSS blur 40px is a Gaussian with a standard deviation of 20. The square's
	edges sit `reach` (three deviations) in from the texture's, so it has faded
	to nothing there. The addon cuts 120px corners (reach plus three deviations
	in, where the edge is solid) and stretches the strips between them.
	"""
	mask = Image.new("L", (size, size))
	ImageDraw.Draw(mask).rectangle((reach, reach, size - reach - 1, size - reach - 1), fill=255)
	mask = mask.filter(ImageFilter.GaussianBlur(blur))
	img = Image.new("RGBA", (size, size), WHITE)
	img.putalpha(mask)
	return img


def tick(w=16, h=64):
	"""A rounded bar for the dial's minute ticks."""
	img = canvas((w, h))
	d = ImageDraw.Draw(img)
	d.rounded_rectangle((3 * SS, 2 * SS, (w - 3) * SS, (h - 2) * SS), radius=4 * SS, fill=WHITE)
	return shrink(img, (w, h))


def segment(size=64, radius=27, width=5, sweep=62):
	"""One arc of a five-part ring, centered on 12 o'clock."""
	img = canvas(size)
	d = ImageDraw.Draw(img)
	c = size * SS / 2
	r, w = radius * SS, width * SS
	d.arc((c - r, c - r, c + r, c + r), -90 - sweep / 2, -90 + sweep / 2, fill=WHITE, width=w)
	return shrink(img, size)


def diamond(size=32, outline=False):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	c = size * SS / 2
	r = (size / 2 - 4) * SS
	pts = [(c, c - r), (c + r, c), (c, c + r), (c - r, c)]
	if outline:
		d.polygon(pts, outline=WHITE, width=3 * SS)
	else:
		d.polygon(pts, fill=WHITE)
	return shrink(img, size)


def circle(size=32, outline=False):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	m = 4 * SS
	box = (m, m, size * SS - m, size * SS - m)
	if outline:
		d.ellipse(box, outline=WHITE, width=3 * SS)
	else:
		d.ellipse(box, fill=WHITE)
	return shrink(img, size)


def skull(size=32):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	s = SS * size / 32
	# Cranium and jaw.
	d.ellipse((5 * s, 3 * s, 27 * s, 23 * s), fill=WHITE)
	d.rounded_rectangle((9 * s, 17 * s, 23 * s, 28 * s), radius=2 * s, fill=WHITE)
	clear = (0, 0, 0, 0)
	# Eyes, nose and teeth gaps are cut out.
	d.ellipse((9 * s, 11 * s, 15 * s, 17 * s), fill=clear)
	d.ellipse((17 * s, 11 * s, 23 * s, 17 * s), fill=clear)
	d.polygon([(16 * s, 17 * s), (14.5 * s, 20.5 * s), (17.5 * s, 20.5 * s)], fill=clear)
	for x in (13.5, 18.5):
		d.rectangle((x * s - 0.6 * s, 24 * s, x * s + 0.6 * s, 28 * s), fill=clear)
	return shrink(img, size)


def lock(size=32):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	s = SS * size / 32
	d.arc((9 * s, 3 * s, 23 * s, 19 * s), 180, 360, fill=WHITE, width=int(3 * s))
	d.line((10.5 * s, 11 * s, 10.5 * s, 15 * s), fill=WHITE, width=int(3 * s))
	d.line((21.5 * s, 11 * s, 21.5 * s, 15 * s), fill=WHITE, width=int(3 * s))
	d.rounded_rectangle((6 * s, 14 * s, 26 * s, 29 * s), radius=2.5 * s, fill=WHITE)
	d.ellipse((14 * s, 18.5 * s, 18 * s, 22.5 * s), fill=(0, 0, 0, 0))
	return shrink(img, size)


def cross(size=32):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	m, e = 9 * SS, (size - 9) * SS
	d.line((m, m, e, e), fill=WHITE, width=3 * SS)
	d.line((m, e, e, m), fill=WHITE, width=3 * SS)
	return shrink(img, size)


# The hourglass lives on a 64x64 canvas. The Lua side crops the sand layers by
# these rows (HOURGLASS in Themes.lua must match).
HG_TOP_SAND = (12, 31)  # Rows the top bulb's sand fills when full.
HG_PILE = (42, 57)  # Rows the bottom pile fills when the top is empty.


def hourglass_glass_path(s):
	"""Outline of the glass, as a polygon on a 64-unit canvas."""
	pts = []
	# Top-left to the neck to bottom-left, then mirrored back up the right.
	steps = 24
	left = []
	for i in range(steps + 1):
		t = i / steps  # 0 at the top cap, 1 at the bottom cap.
		y = 7 + t * 50
		# Width bulges out in each bulb and pinches at the neck (y = 32).
		k = abs(y - 32) / 25
		half = 2.2 + 13.8 * (k ** 0.75)
		left.append((32 - half, y))
	right = [(64 - x, y) for x, y in reversed(left)]
	pts = left + right
	return [(x * s, y * s) for x, y in pts]


def hourglass_frame(size=64):
	img = canvas(size)
	d = ImageDraw.Draw(img)
	s = SS * size / 64
	d.polygon(hourglass_glass_path(s), outline=WHITE, width=int(2.4 * s))
	# Caps and the two posts.
	d.rounded_rectangle((12 * s, 2 * s, 52 * s, 8 * s), radius=1.5 * s, fill=WHITE)
	d.rounded_rectangle((12 * s, 56 * s, 52 * s, 62 * s), radius=1.5 * s, fill=WHITE)
	d.line((13.5 * s, 8 * s, 13.5 * s, 56 * s), fill=WHITE, width=int(1.6 * s))
	d.line((50.5 * s, 8 * s, 50.5 * s, 56 * s), fill=WHITE, width=int(1.6 * s))
	return shrink(img, size)


def hourglass_sand(size=64, rows=(0, 0)):
	"""Sand filling the glass between two rows."""
	img = canvas(size)
	s = SS * size / 64
	mask = canvas(size)
	ImageDraw.Draw(mask).polygon(hourglass_glass_path(s), fill=WHITE)
	mask = mask.filter(ImageFilter.MinFilter(int(3 * s) | 1))  # Stay inside the outline.
	band = canvas(size)
	ImageDraw.Draw(band).rectangle((0, rows[0] * s, size * s, rows[1] * s), fill=WHITE)
	img.paste(band, (0, 0), mask)
	return shrink(img, size)


def compose_icon(layers, size=64):
	out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
	for layer, color in layers:
		layer = layer.resize((size, size), Image.LANCZOS)
		tinted = Image.new("RGBA", (size, size), color + (0,))
		tinted.putalpha(layer.getchannel("A"))
		out = Image.alpha_composite(out, tinted)
	return out


def main():
	os.makedirs(OUT, exist_ok=True)
	save_tga(ring(), "Ring")
	save_tga(ring(64, 27, 3), "RingThin")
	save_tga(disc(), "Disc")
	save_tga(glow(), "Glow")
	save_tga(swirl(), "Swirl")
	save_tga(slate(), "Slate")
	save_tga(shadow(), "Shadow")
	save_tga(tick(), "Tick")
	save_tga(segment(), "Segment")
	save_tga(diamond(), "Diamond")
	save_tga(diamond(outline=True), "DiamondLine")
	save_tga(circle(), "Dot")
	save_tga(circle(outline=True), "DotLine")
	save_tga(skull(), "Skull")
	save_tga(lock(), "Lock")
	save_tga(cross(), "Close")
	frame = hourglass_frame()
	top = hourglass_sand(rows=HG_TOP_SAND)
	pile = hourglass_sand(rows=HG_PILE)
	save_tga(frame, "Hourglass")
	save_tga(top, "SandTop")
	save_tga(pile, "SandPile")

	# Minimap icons, one per theme, in color.
	bronze, sand = (216, 176, 106), (226, 184, 102)
	save_tga(compose_icon([(frame, bronze), (hourglass_sand(rows=(22, 31)), sand), (hourglass_sand(rows=(48, 57)), sand)]), "IconSandglass")
	sw = swirl(64)
	rim = compose_icon([(ring(64, 29, 4), (90, 98, 122))])
	save_tga(Image.alpha_composite(sw, rim), "IconPortals")
	dial = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
	bg = compose_icon([(disc(64, 31), (14, 17, 22))])
	dial = Image.alpha_composite(dial, bg)
	seg = segment(64, 24, 6, 60)
	for i in range(5):
		color = (231, 180, 90) if i < 3 else (95, 209, 138)
		dial = Image.alpha_composite(dial, compose_icon([(seg.rotate(-72 * i, resample=Image.BICUBIC), color)]))
	save_tga(dial, "IconDial")
	print("Wrote textures to", os.path.normpath(OUT))


if __name__ == "__main__":
	main()
