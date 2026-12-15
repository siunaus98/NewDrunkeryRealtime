"""Curated vector recipes for finished food; never reuses raw ingredient art.

Only the explicitly listed dishes are rewritten. The same food group feeds
menu, unplated world and plated variants so the identity stays consistent.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "ArtResource" / "Generated"
DEFS = '''<defs>
<linearGradient id="leaf" x2=".3" y2="1"><stop stop-color="#acd48a"/><stop offset="1" stop-color="#487447"/></linearGradient>
<linearGradient id="gold" x2=".3" y2="1"><stop stop-color="#ffdfa0"/><stop offset="1" stop-color="#bc753e"/></linearGradient>
<linearGradient id="meat" x2=".3" y2="1"><stop stop-color="#dc9a66"/><stop offset=".5" stop-color="#b66340"/><stop offset="1" stop-color="#85412f"/></linearGradient>
<linearGradient id="pink" x2=".4" y2="1"><stop stop-color="#f4b2a1"/><stop offset="1" stop-color="#ba635b"/></linearGradient>
<linearGradient id="cream" x2=".2" y2="1"><stop stop-color="#fff4d5"/><stop offset="1" stop-color="#d5ad72"/></linearGradient>
<linearGradient id="berry" x2=".4" y2="1"><stop stop-color="#e8ac7d"/><stop offset="1" stop-color="#b3616a"/></linearGradient>
<linearGradient id="jelly" x2=".4" y2="1"><stop stop-color="#f2c3d8"/><stop offset=".5" stop-color="#c78cbd"/><stop offset="1" stop-color="#a166a1"/></linearGradient>
</defs>'''

def path(d, fill="none", stroke="#594332", width=2.4, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round" {extra}/>'

def ellipse(x, y, rx, ry, fill, stroke="#594332", width=2):
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>'

def group(body, transform):
    return f'<g transform="{transform}">{body}</g>'

def herb(x, y, scale=1):
    body = path("M0 10V-8", stroke="#4d7047", width=2)
    body += path("M0 0q-12 0-10-8 8-2 10 8M0 5q12-1 10-9-8-1-10 9", "#7eaa64", "#4d7047", 1.5)
    return group(body, f"translate({x} {y}) scale({scale})")

def seeds(points):
    return ''.join(ellipse(x, y, 1.7, 1.05, "#ffdf91", "none") for x, y in points)

def leaf(x, y, rotation, scale=1):
    body = path("M0 14Q-24 5-18-10q12-12 20 4 14-13 22-2 4 15-24 22z", "url(#leaf)", width=2)
    body += path("M0 12L0-2m0 8L-10-3m10 9L12-3", stroke="#d2e2a4", width=1.5)
    return group(body, f"translate({x} {y}) rotate({rotation}) scale({scale})")

def salad():
    body = leaf(44, 69, -25, 1.25) + leaf(79, 65, 20, 1.2) + leaf(65, 49, 3, 1.05)
    body += path("M33 69q25 10 52-12M37 76q27 10 51-10", stroke="#f6e6b4", width=3.4)
    body += seeds([(47, 59), (67, 52), (82, 65), (57, 78)])
    return body

def fruit():
    body = ellipse(64, 81, 43, 10, "#8b6459", "none")
    for x, y, angle in [(42, 64, -32), (62, 55, -8), (82, 62, 25), (58, 77, 8)]:
        wedge = path("M-20-8Q0-19 20-8L8 12q-11 10-21-1z", "#b3bf71")
        wedge += path("M-16-7Q0-13 15-7L5 9q-7 5-14-2z", "#f8df9b", "#e5b863", 1.1)
        wedge += path("M-6-5q-3 8 5 9M5-6L2 0", stroke="#fbf2ca", width=2)
        body += group(wedge, f"translate({x} {y}) rotate({angle})")
    return body + herb(91, 47, .6) + path("M31 89q23 8 49 2", stroke="#edc587", width=2)

def roll(poultry=False):
    body = path("M23 56l19-20 53 24-19 30z", "url(#leaf)")
    body += path("M27 57l48 26M34 48l50 24", stroke="#dbdfab", width=2.6)
    for x, y in [(45, 53), (79, 72)]:
        body += ellipse(x, y, 23, 16, "#e0c985")
        body += ellipse(x, y-2, 19, 12, "url(#cream)" if poultry else "url(#pink)")
        body += path(f"M{x-12} {y-3}q14-9 23 2q-12 11-20 3", stroke="#7d975a", width=3)
        body += path(f"M{x-7} {y-3}l8 5", stroke="#fff0c9", width=2.6)
    return body + herb(98, 45, .6)

def poultry_salad():
    body = leaf(45, 74, -22, 1.15) + leaf(82, 72, 24, 1.1)
    for x, y in [(39, 65), (57, 55), (78, 54), (89, 70)]:
        body += path(f"M{x-12} {y-7}q13-11 24 1l-2 13q-12 9-23-2z", "url(#cream)")
        body += path(f"M{x-6} {y-3}l13 5m-10-1l-2 7", stroke="#d9aa75", width=1.7)
    return body + seeds([(46, 64), (66, 52), (84, 69)]) + path("M38 84q24 7 47-2", stroke="#f8dfb0", width=3)

def cold_cutlet():
    body = path("M24 78q40 16 81-2-7 20-39 19-33-1-42-17z", "#79915b")
    for x, y in [(39, 72), (59, 60), (81, 66)]:
        body += path(f"M{x-15} {y-7}q14-10 29 1l-2 16q-16 9-30-2z", "url(#pink)")
        body += path(f"M{x-12} {y-6}q13-4 23 2", stroke="#f7d6b7", width=3)
    for x, y in [(32, 45), (51, 39), (72, 38), (94, 44)]:
        body += path(f"M{x-9} {y}l8-9 14 6-4 12z", "#e9ca85", width=1.5)
    return body + herb(99, 82, .55)

def roast(x, y, scale=1, color="url(#meat)", angle=0):
    body = path("M-23-9q5-15 28-12 24 4 21 23-4 19-28 17-26-3-21-28z", color)
    body += path("M-17-11q16-10 31-1", stroke="#efbd81", width=3)
    body += path("M-10-8L2 6M1-12l13 14", stroke="#74412e", width=3.2)
    return group(body, f"translate({x} {y}) rotate({angle}) scale({scale})")

def double_roast():
    return roast(47, 56, 1, angle=-15) + roast(78, 75, 1, angle=12) + herb(96, 44, .65) + path("M23 90q17 8 39 2", stroke="#bc8150", width=3)

def skewers():
    body = ""
    for x, y in [(43, 61), (78, 65)]:
        body += path(f"M{x-20} {y+35}l42-69", stroke="#d3aa6f", width=4)
        for dx, dy in [(-10, 15), (1, -1), (12, -17)]:
            body += group(roast(0, 0, .4), f"translate({x+dx} {y+dy})")
    return body + herb(98, 82, .65)

def roast_fan():
    body = path("M20 83q42-19 85 1-24 16-66 11z", "#9e6744", width=2)
    for x, y in [(33, 72), (48, 64), (63, 58), (78, 52)]:
        body += path(f"M{x-11} {y-7}l26 5-4 20-27-5z", "url(#meat)")
        body += path(f"M{x-6} {y-2}l15 3", stroke="#edbb88", width=3)
    return body + herb(29, 49, .7) + seeds([(47, 64), (68, 70), (82, 59)])

def cold_platter():
    body = leaf(42, 73, -22, 1.1) + leaf(83, 69, 24, 1.15)
    for x, y, a in [(44, 53, -15), (65, 50, 3), (79, 65, 22)]:
        tile = path("M-12-11l24 1 2 24-26-1z", "#f3d9b0")
        tile += path("M-8-6l16 1m-16 6l16 1", stroke="#d7b17c", width=1.4)
        body += group(tile, f"translate({x} {y}) rotate({a})")
    return body + herb(62, 82, .65) + seeds([(33, 69), (55, 51), (84, 57)])

def leaf_shards():
    body = leaf(43, 70, -15, 1.1) + leaf(77, 67, 24, 1.3)
    for x, y in [(42, 55), (65, 62), (83, 47)]:
        body += ellipse(x, y, 12, 10, "#e8b36c")
        body += ellipse(x, y-1, 8, 6, "#f5dfb0", "#ba8c53", 1)
    return body + seeds([(44, 57), (53, 72), (82, 48), (68, 63)]) + herb(96, 80, .6)

def cake():
    body = path("M25 61l38-29 43 25-40 34z", "url(#gold)")
    body += path("M25 61v17l41 25V84M66 84l40-27v19l-40 27", "#ae7147")
    body += path("M26 67l40 24 39-27", stroke="#eee0ab", width=5)
    body += path("M26 73l40 24 39-27", stroke="#925265", width=4)
    body += seeds([(50, 49), (66, 43), (80, 54), (63, 64), (91, 61)])
    return body + herb(25, 42, .5)

def sunrise():
    body = cake()
    body += path("M41 48q17-29 37-10 8 9-4 16-17 12-33-6z", "#f0bd6c")
    body += path("M43 48q17-15 30-5", stroke="#fff0c7", width=3)
    return body + herb(93, 41, .55)

def flower_dessert():
    body = path("M28 75q3-21 34-22 34 0 39 22l-7 19H34z", "url(#gold)")
    body += path("M34 75q30-11 60 0v13q-27 14-60 0z", "#b76b70")
    body += path("M30 69q9-18 33-18 24 0 34 18-5 16-32 16-27-1-35-16z", "#ffdfa4")
    for x, y, a in [(48, 51, -35), (66, 42, 0), (83, 51, 35)]:
        body += group(path("M0 13q-17-5-13-17 12-11 20 0 10 10-7 17z", "#f3d2a5", "#b77a55", 1.5), f"translate({x} {y}) rotate({a})")
    return body + ellipse(65, 56, 8, 6, "#e9a74c") + seeds([(45, 77), (77, 75)])

def boss_worm():
    body = path("M22 81q38-30 84-1-5 20-41 20-35 1-43-19z", "#9c5940")
    body += path("M31 60l19-25 27-5 23 30-17 25-34-3z", "#e2ae6b", width=3)
    body += path("M50 35l14 28 13-33M64 63l-15 19m15-19l19 22M31 60l33 3 36-3", stroke="#aa673f", width=2)
    body += path("M44 50l6-9 12 21", stroke="#ffe4a7", width=3)
    return body + leaf(26, 71, -35, .65) + herb(100, 76, .6) + seeds([(42, 88), (76, 89)])

def boss_scorpion():
    body = path("M20 85q38-19 86 0-10 17-43 17-28-1-43-17z", "#b77643")
    body += path("M35 68L28 40l11-18 12 15-7 17 19 14 18-20-5-17 12-9 15 25-7 26-30 18z", "url(#meat)", width=3)
    body += path("M37 40l3-9m-2 27l23 19 23-11 7-18", stroke="#f2bd7c", width=4)
    return body + leaf(30, 83, -20, .6) + herb(101, 79, .55) + seeds([(50, 91), (84, 85)])

def boss_vulture():
    body = path("M22 85q39-31 85 0-9 17-42 17-31 0-43-17z", "#d6ad64")
    body += roast(63, 57, 1.25, "url(#meat)", -8)
    body += path("M49 49q14-9 27 0l-8 21q-14-6-19-21z", "#e8bc8f", "#7f4f39", 1.5)
    body += path("M32 82l10-13 10 15M77 82l10-14 10 14", "#f4d492", width=1.5)
    return body + herb(32, 51, .8) + herb(98, 66, .6) + seeds([(57, 92), (76, 90)])

def boss_monitor():
    body = path("M21 86q39-22 87-1-5 22-43 21-38 1-44-20z", "#bc914d")
    for x, y in [(39, 72), (55, 59), (72, 46), (88, 34)]:
        body += path(f"M{x-14} {y-9}q12-8 28 5l-4 20q-17 3-29-9z", "url(#meat)")
        body += path(f"M{x-8} {y-3}l16 7", stroke="#f7ce91", width=3.5)
    return body + leaf(30, 85, -20, .7) + herb(100, 82, .7) + seeds([(60, 94), (77, 94)])

def lamb_rack():
    body = path("M27 78L39 44q29-16 51 9l9 30q-29 20-72-5z", "url(#meat)", width=3)
    for x, y in [(42, 44), (56, 40), (71, 43), (83, 50)]:
        body += path(f"M{x} {y}l5-19q-6-9-10-2l-2 18", "#f8e6bf", "#7d5d43", 2)
    body += path("M34 65q28-18 55 7M40 75q21-9 46 5", stroke="#e7ab66", width=3)
    return body + herb(26, 86, .7) + seeds([(48, 59), (64, 66), (80, 71)])

def poultry_pinwheels():
    body = ""
    for x, y, angle in [(43, 53, -25), (70, 48, -5), (84, 75, 12)]:
        roll_body = path("M-17-10l28-4 10 22-28 8z", "#d6b77c", width=2)
        roll_body += ellipse(0, 2, 17, 14, "url(#cream)")
        roll_body += path("M-11 1q1-10 12-8 13 6 4 14-7 6-13-2 4-7 10-2", stroke="#7b9d5a", width=3)
        body += group(roll_body, f"translate({x} {y}) rotate({angle})")
    return body + herb(34, 85, .65)

def roast_vegetables():
    body = path("M23 82q37-14 83-1-7 17-42 17-32-1-41-16z", "#a75f36", width=2)
    for x, y, angle in [(35, 63, -28), (56, 51, -8), (79, 48, 17), (94, 68, 38)]:
        wedge = path("M-10 13L-5-17Q15-22 18-5L8 18z", "url(#gold)")
        wedge += path("M-3 9L6-12", stroke="#fff0bb", width=3)
        body += group(wedge, f"translate({x} {y}) rotate({angle})")
    return body + seeds([(33, 79), (46, 84), (61, 80), (77, 85), (91, 79)]) + herb(23, 48, .65)

def royal_mixed():
    body = path("M20 80q39-24 87 0-7 18-44 20-33-2-43-20z", "#ad6e44")
    body += roast(41, 56, .85, angle=-27)
    body += path("M65 43l32 7-5 33-34-7z", "url(#meat)", width=2.8)
    body += path("M70 51l19 4m-20 6l19 4m-20 7l19 4", stroke="#efc694", width=2.5)
    body += leaf(43, 83, -10, .65)
    body += path("M78 90l11-13 13 11-10 7z", "#f2d59b", width=1.6)
    return body + herb(100, 38, .65)

def camel_twins():
    body = path("M25 83q38-15 78-2-9 15-38 15-28 0-40-13z", "#7c4c38")
    for x, y, angle in [(45, 59, -25), (81, 63, 20)]:
        stack = path("M-16-18q19-9 33 0l-2 37q-17 10-33-1z", "url(#meat)", width=2.5)
        stack += ellipse(0, -18, 17, 9, "#e2ab77")
        stack += path("M-13-1q15 9 27 0m-26 11q15 8 25 0", stroke="#e1b389", width=2.2)
        body += group(stack, f"translate({x} {y}) rotate({angle})")
    return body + leaf(67, 89, 10, .65) + herb(23, 49, .55)

def sunrise_tart():
    body = path("M22 67q41-13 84 0l-6 22q-36 15-72-1z", "url(#gold)", width=2.5)
    body += ellipse(64, 65, 42, 21, "#f7dda2")
    body += ellipse(64, 64, 34, 15, "#ba6d6f", "#c5965b", 1.5)
    for x, y, angle in [(40, 64, -35), (52, 53, -20), (70, 53, 15), (86, 64, 35), (66, 72, 0)]:
        petal = path("M-11 0Q0-19 12 0L0 10z", "#f0bc70", "#c4854e", 1.5)
        petal += path("M-6-1q6-8 12 0", stroke="#fff0c2", width=2)
        body += group(petal, f"translate({x} {y}) rotate({angle})")
    return body + herb(95, 42, .55) + seeds([(40, 82), (64, 87), (87, 81)])

def fowl_cake():
    body = path("M25 63q0-28 39-28 39 0 39 28l-5 23q-34 17-68 0z", "url(#gold)", width=2.5)
    body += path("M27 65q35 17 74 0v11q-38 20-74 0z", "#8c5439")
    body += path("M28 64q36 12 72 0M31 79q31 11 67 0", stroke="#eee1a5", width=5)
    body += path("M34 46q29-15 59 1", stroke="#ffe7b1", width=4)
    return body + seeds([(44, 44), (64, 40), (83, 47), (54, 53), (74, 54)])

def pot_food(kind):
    # Distinct edible silhouettes and serving vessels, never raw ingredient clones.
    if kind == "fowl":
        body = path("M21 61L9 57v22l13 3m84-21 13-4v22l-13 3", stroke="#9f684a", width=5)
        body += path("M18 58h92v30q-7 22-46 22T18 88z", "#a86b4b", width=2.6)
        body += ellipse(64, 58, 46, 23, "#e9bc76") + ellipse(64, 58, 39, 17, "#c08046", "#9b683c", 1.4)
        body += path("M36 65q-10-25 12-30 23-4 23 18l18 9-3 8-20-10q-15 18-30 5z", "url(#gold)")
        body += path("M48 41l4 12m-12-5l10 3", stroke="#fff0bf", width=2.5)
        body += leaf(87, 53, 20, .65)
        return body
    if kind == "oasis":
        body = path("M18 65L7 63v12l13 2m88-12 13-2v12l-13 2", stroke="#566369", width=5)
        body += path("M16 63q48-24 96 0v24q-10 18-48 18-38-1-48-18z", "#485b5d")
        body += ellipse(64, 62, 47, 23, "#bf7948")
        for x, y in [(41, 57), (66, 50), (86, 65)]:
            body += path(f"M{x-11} {y-7}l23 3-3 16-22-4z", "url(#meat)", width=1.7)
        return body + leaf(48, 75, -15, .6) + seeds([(78, 75), (90, 53), (27, 64), (61, 68)])
    if kind == "dill":
        body = path("M24 56q39-19 79 0l-6 38q-33 17-68-1z", "#79988c", width=2.6)
        body += ellipse(64, 55, 40, 21, "#e4c886")
        for x, y, angle in [(43, 54, -20), (64, 49, 4), (85, 59, 25)]:
            tile = path("M-11-9l23 1-2 18-22-2z", "#e4b47a", width=1.7)
            tile += path("M-6-4l12 1m-12 5l10 1", stroke="#9a653f", width=1.7)
            body += group(tile, f"translate({x} {y}) rotate({angle})")
        return body + herb(51, 68, .8) + herb(78, 40, .6) + seeds([(38, 63), (75, 70)])
    if kind == "sweet":
        body = path("M22 58q42-17 84 0-5 38-42 42-36-4-42-42z", "#dfad79", width=2.5)
        body += ellipse(64, 57, 42, 19, "#f0d3a3") + ellipse(64, 56, 35, 14, "#d69b9b", "#ae7778", 1.3)
        body += path("M40 54q20-16 43-1-23 17-43 4 17-9 29 0", stroke="#fff0cc", width=3)
        return body + ellipse(85, 48, 8, 6, "#c68077", "#8f5e51", 1.5) + herb(91, 37, .5)
    if kind == "seared":
        body = path("M30 57h68l-8 38q-23 15-52 0z", "#6b777f", width=2.5)
        body += ellipse(64, 56, 35, 19, "#f2d6a1") + ellipse(64, 55, 29, 14, "#d5a458", "#9c693d", 1.2)
        for x, y in [(45, 55), (62, 48), (79, 55)]:
            body += path(f"M{x-8} {y-4}q9-12 17 0l-4 11-12-1z", "#d38c4d", width=1.5)
            body += path(f"M{x-3} {y-3}l7 4", stroke="#854b36", width=2)
        return body + seeds([(52, 64), (68, 62), (82, 62)])
    if kind == "dill_cup":
        body = path("M30 62l6-23 24 10 19-17 18 20-2 36q-31 24-62 1z", "url(#leaf)", width=2.5)
        body += path("M36 60q29 20 54 0M44 81l-6-20m43 21l9-20", stroke="#d2e2ab", width=2.6)
        body += path("M42 56q20-18 42 0l-3 14-36 1z", "#c4d2a1", width=1.5)
        return body + herb(64, 52, .85) + seeds([(49, 65), (73, 62), (63, 68)])
    body = path("M27 60h74l-8 33q-29 18-58 0z", "#d39b63", width=2.5)
    body += ellipse(64, 58, 38, 20, "#f8d993")
    for x, y, angle in [(43, 57, -25), (62, 48, -5), (82, 56, 25)]:
        petal = path("M0 15q-18-8-12-22Q0-17 12-7q7 15-12 22z", "#edbc74", "#aa7041", 1.5)
        body += group(petal, f"translate({x} {y}) rotate({angle})")
    return body + ellipse(64, 63, 7, 5, "#c98249", "#a96d3e", 1.4) + leaf(86, 77, 22, .45)

ART = {
    "dish_crisp_plate": salad(),
    "dish_sand_potato_plate": fruit(),
    "dish_red_roll": roll(),
    "dish_white_plate": poultry_salad(),
    "dish_sand_potato_cutlet": cold_cutlet(),
    "dish_fowl_sand_roll": poultry_pinwheels(),
    "dish_red_double_roast": double_roast(),
    "dish_hare_skewer": skewers(),
    "dish_camel_thin_roast": roast_fan(),
    "dish_qingmei_leaf_shard": leaf_shards(),
    "dish_stoneflower_cold_plate": cold_platter(),
    "dish_spiced_lamb": lamb_rack(),
    "dish_camel_double_roast": camel_twins(),
    "dish_royal_roast_plate": roast_vegetables(),
    "dish_royal_heat_plate": royal_mixed(),
    "dish_wine_platter": roast(61, 59, 1.3) + path("M30 85q34-9 65-2-15 14-40 11z", "#9f6173", "#674238", 1.8) + herb(98, 66, .6),
    "dish_golden_baked_cake": cake(),
    "dish_sunrise_banquet": sunrise_tart(),
    "dish_stoneflower_honey_feast": flower_dessert(),
    "dish_sandworm_royal_heat_plate": boss_worm(),
    "dish_scorpion_sunplate": boss_scorpion(),
    "dish_vulture_feather_feast": boss_vulture(),
    "dish_monitor_royal_banquet": boss_monitor(),
    "dish_golden_fowl_cake": fowl_cake(),
    "dish_fowl_pot": pot_food("fowl"),
    "dish_oasis_hotpot": pot_food("oasis"),
    "dish_dill_fowl_pot": pot_food("dill"),
    "dish_qingmei_sweet_bowl": pot_food("sweet"),
    "dish_qingmei_seared_cup": pot_food("seared"),
    "dish_dill_sand_potato_cup": pot_food("dill_cup"),
    "dish_stoneflower_baked_cup": pot_food("flower"),
}

PLATE = ellipse(64, 85, 52, 25, "#d1a878") + ellipse(64, 79, 52, 25, "#f1dfbb") + ellipse(64, 78, 44, 18, "#fff0d2", "#c7ab7d", 1.5)

def document(body):
    return '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128" data-art-direction="finished-cuisine-v2">\n' + DEFS + body + "\n</svg>\n"

if __name__ == "__main__":
    for name, body in ART.items():
        (ROOT / "Dish" / f"{name}.svg").write_text(document(body), encoding="utf-8")
        (ROOT / "DishPlated" / f"{name}.svg").write_text(document(PLATE + body), encoding="utf-8")
        prepared = ROOT / "DishPrepared" / f"{name}.svg"
        if prepared.exists():
            prepared.write_text(document(body), encoding="utf-8")
    print(f"Refreshed {len(ART)} dishes and {len(ART)} plated counterparts.")
