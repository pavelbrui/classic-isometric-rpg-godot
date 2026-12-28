#!/usr/bin/env python3
"""Generate campaign mission fixtures 09-21 (original content).

Classic Allods themes (bandit treasure, adamantine mines, lost caravan,
squirrel attack, stone web, dragon slayer, druid grove, medicine,
mire guide, astrologer, amulet riddle, oracle, sword chase) with original
maps, texts and names. Deterministic: re-running reproduces the same
fixtures and appends any missing EN/RU rows to localization/ui.csv.

Usage: python3 tools/generate_campaign_missions.py
"""
import csv
import json
import random
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "content" / "fixtures"
CSV_PATH = ROOT / "localization" / "ui.csv"

HEROES = {
    "hero_lyra": ("Lyra", 100, 18, 4, 100,
                  ["spark", "frost_nova", "lightning", "fireball", "mend", "blessing"]),
    "hero_bram": ("Bram", 120, 24, 1, 60, ["spark"]),
    "hero_nyx": ("Nyx", 85, 20, 3, 80, ["spark", "frost_nova", "lightning", "mend"]),
    "hero_sella": ("Sella", 95, 23, 4, 70, ["frost_shard", "chain_spark"]),
    "hero_mira": ("Mira", 90, 14, 4, 110, ["mend", "blessing", "renewal", "spark"]),
}
PARTY_4 = ["hero_lyra", "hero_bram", "hero_nyx", "hero_sella"]
PARTY_5 = PARTY_4 + ["hero_mira"]
SPAWN_OFFSETS = [(0, 0), (0, 1), (1, 0), (1, 1), (0, 2)]


def hero(hero_id, spawn):
    name, hp, damage, rng, resource, abilities = HEROES[hero_id]
    idx = (PARTY_5.index(hero_id))
    dx, dy = SPAWN_OFFSETS[idx]
    return {"id": hero_id, "name": name, "kind": "hero", "faction": "party",
            "cell": [spawn[0] + dx, spawn[1] + dy], "hp": hp, "max_hp": hp,
            "damage": damage, "range": rng, "resource": resource,
            "max_resource": resource, "abilities": abilities,
            "name_key": f"unit.{hero_id}.name"}


def npc(unit_id, name, cell, **extra):
    unit = {"id": unit_id, "name": name, "kind": "npc", "faction": "neutral",
            "cell": list(cell), "hp": 90, "max_hp": 90, "damage": 0, "range": 1,
            "abilities": [], "name_key": f"unit.{unit_id}.name"}
    unit.update(extra)
    return unit


def enemy(unit_id, name, cell, hp, damage, **extra):
    unit = {"id": unit_id, "name": name, "name_key": f"unit.{unit_id}.name",
            "kind": "enemy", "faction": "wild", "cell": list(cell),
            "hp": hp, "max_hp": hp, "damage": damage, "range": 1, "abilities": []}
    unit.update(extra)
    return unit


def build_map(spec, units):
    width, height = spec["size"]
    blocked = set()
    for (x0, y0, x1, y1) in spec.get("blocked_rects", []):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                blocked.add((x, y))
    terrain = {}
    for kind, x0, y0, x1, y1 in spec.get("terrain_rects", []):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                terrain[(x, y)] = kind
    for (x0, y0, x1, y1) in spec.get("roads", []):
        x, y = x0, y0
        while True:
            terrain[(x, y)] = "path"
            blocked.discard((x, y))
            if (x, y) == (x1, y1):
                break
            if x != x1:
                x += 1 if x1 > x else -1
            if y != y1:
                y += 1 if y1 > y else -1
    gate_cell = None
    if spec.get("mechanics", {}).get("gates"):
        gate_cell = tuple(spec["mechanics"]["gates"][0]["cell"])
        blocked.discard(gate_cell)
    unit_cells = {tuple(u["cell"]) for u in units}
    assert len(unit_cells) == len(units), f"{spec['id']}: duplicate spawn cells"
    waypoints = set()
    for route_key in ("caravan", "escort"):
        route = spec.get("mechanics", {}).get(route_key, {})
        waypoints.update(tuple(w) for w in route.get("waypoints", []))
    props = {}
    for kind, x, y in spec.get("props", []):
        props[(x, y)] = kind

    def passable(cell, gate_open=True):
        if not (0 <= cell[0] < width and 0 <= cell[1] < height):
            return False
        if cell in blocked:
            return False
        if cell == gate_cell:
            return gate_open
        kind = props.get(cell)
        return kind is None or kind in ("bush", "campfire", "signpost", "gate_open")

    def reachable(start, gate_open=True):
        seen = {start}
        queue = deque([start])
        while queue:
            x, y = queue.popleft()
            for nxt in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nxt not in seen and passable(nxt, gate_open):
                    seen.add(nxt)
                    queue.append(nxt)
        return seen

    spawn = tuple(units[0]["cell"])
    # Deterministic scatter that never seals the map or covers key cells.
    rng = random.Random(spec["seed"])
    kinds, count = spec.get("scatter", ([], 0))
    placed = 0
    attempts = 0
    while placed < count and attempts < count * 40:
        attempts += 1
        cell = (rng.randrange(width), rng.randrange(height))
        if (cell in blocked or cell in props or cell in unit_cells
                or cell in waypoints or cell == gate_cell
                or terrain.get(cell) in ("path", "bridge", "water")
                or max(abs(cell[0] - spawn[0]), abs(cell[1] - spawn[1])) <= 2):
            continue
        kind = kinds[rng.randrange(len(kinds))]
        props[cell] = kind
        reach = reachable(spawn, gate_open=True)
        ok = all(
            any((ux + dx, uy + dy) in reach for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            for ux, uy in unit_cells)
        ok = ok and all(w in reach for w in waypoints)
        if ok:
            placed += 1
        else:
            del props[cell]
    # Final connectivity assertion (gate open): every unit approachable.
    reach = reachable(spawn, gate_open=True)
    for ux, uy in unit_cells:
        assert any((ux + dx, uy + dy) in reach
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))), \
            f"{spec['id']}: unit at {(ux, uy)} unreachable"
    for w in waypoints:
        assert w in reach, f"{spec['id']}: waypoint {w} unreachable"
    if gate_cell:
        reach_closed = reachable(spawn, gate_open=False)
        lever = [u for u in units if u.get("role") == "lever"]
        assert lever and tuple(lever[0]["cell"]) in reach_closed or \
            any((lever[0]["cell"][0] + dx, lever[0]["cell"][1] + dy) in reach_closed
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))), \
            f"{spec['id']}: lever unreachable with gate closed"
    return {
        "width": width, "height": height, "tile_count": 4,
        "tile_palette": {"grass": 0, "path": 1, "water": 2, "moss": 3},
        "blocked": sorted([list(c) for c in blocked]),
        "decor": [],
        "terrain": [{"cell": list(c), "kind": k} for c, k in sorted(terrain.items())],
        "props": [{"cell": list(c), "kind": k} for c, k in sorted(props.items())],
    }


def quest(spec):
    return {"id": f"quest_{spec['slug']}", "title_key": f"quest.{spec['slug']}.title",
            "title": spec["title_en"], "stages": spec["stages"],
            "initial_stage": spec["stages"][0]}


def trigger(spec, suffix, event, from_stage, to_stage, **extra):
    entry = {"id": f"trigger_{spec['slug']}_{suffix}", "event": event,
             "quest_id": f"quest_{spec['slug']}",
             "from_stage": from_stage, "to_stage": to_stage}
    entry.update(extra)
    return entry


MISSIONS = [
    {
        "number": 9, "id": "bandit_treasure_09", "slug": "bandit_treasure",
        "title_en": "The Bandit Treasure", "title_ru": "Сокровище бандитов",
        "size": (34, 28), "seed": 909, "spawn": (3, 14), "party": PARTY_4,
        "dialogue_en": "Bandits buried a tax chest in the pines east of here and guard it like a shrine. Their chief walks the camp road — follow his patrol and the chest is yours.",
        "dialogue_ru": "Бандиты закопали налоговый сундук в соснах к востоку и сторожат его, как святыню. Их главарь ходит по лагерной дороге — идите за его патрулём, и сундук ваш.",
        "roads": [(3, 14, 28, 14), (28, 14, 28, 8)],
        "terrain_rects": [("dark_grass", 18, 2, 33, 12), ("moss", 8, 20, 16, 27)],
        "blocked_rects": [(14, 4, 15, 9), (14, 19, 15, 24)],
        "props": [("campfire", 27, 10), ("chest", 29, 7), ("haystack", 26, 12),
                  ("house", 30, 11), ("signpost", 10, 13)],
        "scatter": (["pine", "oak", "bush", "rock"], 46),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 14))],
        "enemies": [
            enemy("enemy_bandit_scout_09", "Bandit Scout", (17, 13), 44, 11, range=3,
                  patrol=[[17, 13], [21, 13], [21, 16], [17, 16]]),
            enemy("enemy_bandit_blade_09", "Bandit Blade", (23, 11), 58, 15),
            enemy("enemy_bandit_archer_09", "Bandit Archer", (25, 15), 46, 13, range=4),
            enemy("enemy_bandit_chief_09", "Bandit Chief", (28, 9), 135, 24, is_boss=True,
                  grade=2, patrol=[[28, 9], [28, 13], [25, 13]]),
        ],
        "enemy_names_ru": {"enemy_bandit_scout_09": "Бандит-разведчик",
                           "enemy_bandit_blade_09": "Бандит-рубака",
                           "enemy_bandit_archer_09": "Бандит-лучник",
                           "enemy_bandit_chief_09": "Главарь бандитов"},
        "stages": ["briefing", "defeat_chief"],
        "boss": "enemy_bandit_chief_09",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
        "treasure_chests": [{"cell": [29, 7]}],
    },
    {
        "number": 10, "id": "adamantine_mines_10", "slug": "adamantine_mines",
        "title_en": "The Adamantine Mines", "title_ru": "Адамантиновые рудники",
        "size": (34, 26), "seed": 1010, "spawn": (3, 13), "party": PARTY_4,
        "dialogue_en": "The mine gate is shut and the lever rusted stiff, but it still turns. Beyond it, something big has claimed the adamantine seam — miners hear it breathing.",
        "dialogue_ru": "Ворота рудника закрыты, рычаг заржавел, но ещё поворачивается. За ними что-то большое заняло адамантиновую жилу — шахтёры слышат его дыхание.",
        "roads": [(3, 13, 30, 13)],
        "terrain_rects": [("stone", 16, 0, 33, 25), ("rock", 20, 3, 24, 7),
                          ("rock", 20, 18, 24, 22)],
        "blocked_rects": [(16, 0, 16, 11), (16, 15, 16, 25),
                          (20, 3, 24, 7), (20, 18, 24, 22)],
        "props": [("crystal", 29, 6), ("crystal", 30, 19), ("crystal", 27, 13),
                  ("ruin_pillar", 18, 10), ("ruin_pillar", 18, 16), ("chest", 31, 13)],
        "scatter": (["rock", "pine", "stump", "bush"], 34),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 13)),
                 npc("npc_mine_lever", "Mine Gate Lever", (14, 12),
                     role="lever", form="lever", hp=999, max_hp=999)],
        "enemies": [
            enemy("enemy_mine_spider_10", "Mine Spider", (21, 10), 52, 14, form="spider"),
            enemy("enemy_mine_goblin_10", "Mine Goblin", (24, 15), 48, 12, form="goblin"),
            enemy("enemy_mine_shaman_10", "Mine Shaman", (27, 9), 55, 12, range=4,
                  form="goblin_shaman", abilities=["spark", "frost_shard"],
                  resource=60, max_resource=60),
            enemy("enemy_seam_ogre_10", "Seam Ogre", (30, 13), 150, 27, is_boss=True,
                  grade=2, form="ogre"),
        ],
        "enemy_names_ru": {"enemy_mine_spider_10": "Рудничный паук",
                           "enemy_mine_goblin_10": "Рудничный гоблин",
                           "enemy_mine_shaman_10": "Рудничный шаман",
                           "enemy_seam_ogre_10": "Огр жилы"},
        "extra_names": {"npc_mine_lever": ("Mine Gate Lever", "Рычаг ворот рудника")},
        "stages": ["briefing", "open_gate", "defeat_ogre"],
        "boss": "enemy_seam_ogre_10",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
        "mechanics": {"gates": [{"id": "gate_mine", "cell": [16, 13],
                                 "lever_id": "npc_mine_lever", "open": False}]},
        "extra_triggers": [
            {"suffix": "lever", "event": "interaction", "from_stage": "open_gate",
             "to_stage": "defeat_ogre", "source_id": "npc_mine_lever",
             "action": "open_gate", "gate_id": "gate_mine"},
        ],
    },
    {
        "number": 11, "id": "lost_caravan_11", "slug": "lost_caravan",
        "title_en": "The Lost Caravan", "title_ru": "Пропавший обоз",
        "size": (38, 26), "seed": 1111, "spawn": (3, 12), "party": PARTY_5,
        "dialogue_en": "The supply caravan never reached the village — we found it here, wheels intact, drivers fled. Walk it east along the road and keep the raiders off the wagons.",
        "dialogue_ru": "Обоз с припасами не дошёл до деревни — мы нашли его здесь: колёса целы, возницы сбежали. Проведите его на восток по дороге и не подпускайте налётчиков к повозкам.",
        "roads": [(3, 13, 34, 13), (34, 13, 34, 10)],
        "terrain_rects": [("sand", 12, 16, 22, 24), ("dark_grass", 24, 0, 37, 8)],
        "blocked_rects": [(18, 4, 19, 9), (18, 17, 19, 22)],
        "props": [("house", 35, 9), ("house", 33, 8), ("well", 34, 11),
                  ("signpost", 12, 12), ("haystack", 8, 15)],
        "scatter": (["oak", "pine", "bush", "rock"], 40),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 12)),
                 npc("npc_supply_caravan", "Supply Caravan", (5, 13),
                     role="caravan", form="caravan", hp=220, max_hp=220)],
        "enemies": [
            enemy("enemy_raider_wolf_11", "Raider Wolf", (15, 10), 46, 13, form="wolf"),
            enemy("enemy_raider_archer_11", "Raider Archer", (22, 16), 48, 13, range=4),
            enemy("enemy_raider_blade_11", "Raider Blade", (27, 11), 62, 16),
            enemy("enemy_ambush_orc_11", "Ambush Orc", (30, 17), 70, 17, dormant=True,
                  leash_range=40.0, aggro_range=9.0),
            enemy("enemy_ambush_wolf_11", "Ambush Wolf", (31, 8), 50, 14, form="wolf",
                  dormant=True, leash_range=40.0, aggro_range=9.0),
        ],
        "enemy_names_ru": {"enemy_raider_wolf_11": "Волк налётчиков",
                           "enemy_raider_archer_11": "Лучник налётчиков",
                           "enemy_raider_blade_11": "Рубака налётчиков",
                           "enemy_ambush_orc_11": "Орк из засады",
                           "enemy_ambush_wolf_11": "Волк из засады"},
        "extra_names": {"npc_supply_caravan": ("Supply Caravan", "Обоз с припасами")},
        "stages": ["briefing", "escort_caravan"],
        "boss": "enemy_raider_blade_11",
        "rules": {"victory": "caravan_arrives", "defeat": "protected_dies"},
        "mechanics": {
            "caravan": {"unit_id": "npc_supply_caravan",
                        "waypoints": [[12, 13], [21, 13], [29, 13], [34, 12]],
                        "start_radius": 6.0, "move_every_actions": 2},
            "waves": [{"id": "wave_ambush", "at_tick": 1600,
                       "unit_ids": ["enemy_ambush_orc_11", "enemy_ambush_wolf_11"]}],
        },
        "final_trigger": {"suffix": "arrived", "event": "caravan_arrived",
                          "from_stage": "escort_caravan", "source_id": "npc_supply_caravan"},
    },
    {
        "number": 12, "id": "squirrel_attack_12", "slug": "squirrel_attack",
        "title_en": "The Squirrel Attack", "title_ru": "Атака белок",
        "size": (32, 26), "seed": 1212, "spawn": (14, 12), "party": PARTY_5,
        "dialogue_en": "Laugh if you like — the squirrels took the granary roof last night and they are coming back in waves. Hold the village green until their king shows himself.",
        "dialogue_ru": "Смейтесь, если хотите, — белки прошлой ночью взяли крышу амбара и вернутся волнами. Держите деревенскую площадь, пока не покажется их король.",
        "roads": [(2, 13, 29, 13), (15, 2, 15, 23)],
        "terrain_rects": [("dark_grass", 0, 0, 10, 8), ("dark_grass", 22, 17, 31, 25)],
        "blocked_rects": [],
        "props": [("house", 12, 10), ("house", 19, 10), ("house", 12, 16),
                  ("house", 19, 16), ("well", 15, 14), ("haystack", 17, 12),
                  ("campfire", 14, 14)],
        "scatter": (["oak", "autumn", "bush", "pine"], 44),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (16, 12))],
        "enemies": [
            enemy("enemy_squirrel_a1_12", "Feral Squirrel", (4, 4), 30, 9, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_a2_12", "Feral Squirrel", (27, 4), 30, 9, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_a3_12", "Feral Squirrel", (4, 21), 30, 9, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_b1_12", "Bold Squirrel", (3, 12), 38, 11, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_b2_12", "Bold Squirrel", (28, 13), 38, 11, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_b3_12", "Bold Squirrel", (15, 3), 38, 11, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_b4_12", "Bold Squirrel", (16, 22), 38, 11, form="squirrel",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_king_12", "Squirrel King", (28, 21), 110, 19,
                  form="squirrel", is_boss=True, grade=2, dormant=True,
                  leash_range=40.0, aggro_range=12.0),
            enemy("enemy_squirrel_c1_12", "Royal Squirrel", (25, 18), 42, 12,
                  form="squirrel", dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_squirrel_c2_12", "Royal Squirrel", (29, 17), 42, 12,
                  form="squirrel", dormant=True, leash_range=40.0, aggro_range=10.0),
        ],
        "enemy_names_ru": {"enemy_squirrel_a1_12": "Дикая белка",
                           "enemy_squirrel_a2_12": "Дикая белка",
                           "enemy_squirrel_a3_12": "Дикая белка",
                           "enemy_squirrel_b1_12": "Дерзкая белка",
                           "enemy_squirrel_b2_12": "Дерзкая белка",
                           "enemy_squirrel_b3_12": "Дерзкая белка",
                           "enemy_squirrel_b4_12": "Дерзкая белка",
                           "enemy_squirrel_king_12": "Король белок",
                           "enemy_squirrel_c1_12": "Королевская белка",
                           "enemy_squirrel_c2_12": "Королевская белка"},
        "stages": ["briefing", "hold_the_green"],
        "boss": "enemy_squirrel_king_12",
        "rules": {"victory": "survive_waves", "defeat": "no_living_heroes"},
        "mechanics": {"waves": [
            {"id": "wave_squirrels_1", "at_tick": 200,
             "unit_ids": ["enemy_squirrel_a1_12", "enemy_squirrel_a2_12", "enemy_squirrel_a3_12"]},
            {"id": "wave_squirrels_2", "at_tick": 1500,
             "unit_ids": ["enemy_squirrel_b1_12", "enemy_squirrel_b2_12",
                          "enemy_squirrel_b3_12", "enemy_squirrel_b4_12"]},
            {"id": "wave_squirrels_3", "at_tick": 2800,
             "unit_ids": ["enemy_squirrel_king_12", "enemy_squirrel_c1_12",
                          "enemy_squirrel_c2_12"]},
        ]},
    },
    {
        "number": 13, "id": "stone_web_13", "slug": "stone_web",
        "title_en": "The Stone Web", "title_ru": "Каменная паутина",
        "size": (34, 28), "seed": 1313, "spawn": (3, 14), "party": PARTY_5,
        "dialogue_en": "The old quarry gate still works — pull the lever and mind the webs. The queen below turns her prey to stone before she eats; do not let her finish the spell.",
        "dialogue_ru": "Старые ворота каменоломни ещё работают — тяните рычаг и берегитесь паутины. Королева внизу обращает добычу в камень, прежде чем съесть; не дайте ей закончить заклинание.",
        "roads": [(3, 14, 30, 14)],
        "terrain_rects": [("stone", 15, 0, 33, 27), ("swamp", 20, 4, 26, 9),
                          ("swamp", 20, 19, 26, 24), ("moss", 6, 20, 13, 26)],
        "blocked_rects": [(15, 0, 15, 12), (15, 16, 15, 27),
                          (22, 6, 23, 7), (22, 20, 23, 21)],
        "props": [("ruin_wall", 18, 11), ("ruin_wall", 18, 17), ("gravestone", 28, 8),
                  ("gravestone", 29, 20), ("crystal", 31, 14), ("chest", 30, 5)],
        "scatter": (["dead_tree", "rock", "bush", "stump"], 36),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 14)),
                 npc("npc_quarry_lever", "Quarry Gate Lever", (13, 13),
                     role="lever", form="lever", hp=999, max_hp=999)],
        "enemies": [
            enemy("enemy_web_spider_13", "Web Spider", (20, 12), 56, 15, form="spider"),
            enemy("enemy_web_spider_b_13", "Web Spider", (24, 17), 56, 15, form="spider"),
            enemy("enemy_stone_cultist_13", "Stone Cultist", (26, 11), 60, 13, range=4,
                  form="necromancer", abilities=["shadow_bolt", "stone_curse"],
                  resource=80, max_resource=80),
            enemy("enemy_web_queen_13", "Web Queen", (30, 14), 165, 26, is_boss=True,
                  grade=2, form="spider", abilities=["stone_curse", "wither"],
                  resource=90, max_resource=90, range=4),
        ],
        "enemy_names_ru": {"enemy_web_spider_13": "Паук паутины",
                           "enemy_web_spider_b_13": "Паук паутины",
                           "enemy_stone_cultist_13": "Культист камня",
                           "enemy_web_queen_13": "Королева паутины"},
        "extra_names": {"npc_quarry_lever": ("Quarry Gate Lever", "Рычаг ворот каменоломни")},
        "stages": ["briefing", "open_gate", "defeat_queen"],
        "boss": "enemy_web_queen_13",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
        "mechanics": {"gates": [{"id": "gate_quarry", "cell": [15, 14],
                                 "lever_id": "npc_quarry_lever", "open": False}]},
        "extra_triggers": [
            {"suffix": "lever", "event": "interaction", "from_stage": "open_gate",
             "to_stage": "defeat_queen", "source_id": "npc_quarry_lever",
             "action": "open_gate", "gate_id": "gate_quarry"},
        ],
    },
    {
        "number": 14, "id": "dragon_slayer_14", "slug": "dragon_slayer",
        "title_en": "The Dragon Slayer", "title_ru": "Убийца драконов",
        "size": (36, 28), "seed": 1414, "spawn": (3, 14), "party": PARTY_5,
        "dialogue_en": "It nested in the cinder hollow and the cult feeds it tribute. Kill the cultists if you must, but the dragon is the contract — bring it down and the road is free.",
        "dialogue_ru": "Он свил гнездо в пепельной лощине, а культ носит ему дань. Культистов убивайте, если придётся, но контракт — дракон: свалите его, и дорога свободна.",
        "roads": [(3, 14, 26, 14)],
        "terrain_rects": [("sand", 20, 4, 35, 23), ("stone", 27, 8, 35, 19),
                          ("dark_grass", 0, 0, 12, 7)],
        "blocked_rects": [(24, 6, 25, 10), (24, 18, 25, 22)],
        "props": [("ruin_pillar", 28, 10), ("ruin_pillar", 28, 18),
                  ("obelisk", 31, 7), ("chest", 33, 20), ("campfire", 22, 14)],
        "scatter": (["dead_tree", "rock", "pine", "bush"], 38),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 14))],
        "enemies": [
            enemy("enemy_cult_acolyte_14", "Cult Acolyte", (22, 11), 58, 13, range=4,
                  form="necromancer", abilities=["shadow_bolt", "drain_life"],
                  resource=80, max_resource=80),
            enemy("enemy_cult_blade_14", "Cult Blade", (24, 16), 68, 17),
            enemy("enemy_cinder_dragon_14", "Cinder Dragon", (31, 14), 210, 30,
                  is_boss=True, grade=2, form="dragon_fire", range=4,
                  abilities=["fireball", "flame_wave"], resource=100, max_resource=100,
                  aggro_range=9.0, leash_range=16.0),
        ],
        "enemy_names_ru": {"enemy_cult_acolyte_14": "Послушник культа",
                           "enemy_cult_blade_14": "Клинок культа",
                           "enemy_cinder_dragon_14": "Пепельный дракон"},
        "stages": ["briefing", "defeat_dragon"],
        "boss": "enemy_cinder_dragon_14",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
    },
    {
        "number": 15, "id": "druid_grove_15", "slug": "druid_grove",
        "title_en": "The Druid Grove", "title_ru": "Роща друидов",
        "size": (36, 26), "seed": 1515, "spawn": (3, 12), "party": PARTY_5,
        "dialogue_en": "Elder Wren must reach the grove heart to renew the ward, and the dead know it. Walk with her, keep her standing, and the forest will remember you.",
        "dialogue_ru": "Старейшина Рен должна дойти до сердца рощи и обновить оберег, и мёртвые это знают. Идите с ней, не дайте ей пасть — и лес вас запомнит.",
        "roads": [(3, 13, 32, 13), (32, 13, 32, 10)],
        "terrain_rects": [("moss", 10, 16, 20, 24), ("dark_grass", 24, 0, 35, 9),
                          ("swamp", 14, 3, 20, 7)],
        "blocked_rects": [(17, 5, 18, 9), (17, 17, 18, 21)],
        "props": [("obelisk", 32, 9), ("willow", 30, 11), ("willow", 34, 12),
                  ("campfire", 31, 14), ("signpost", 11, 12)],
        "scatter": (["willow", "oak", "bush", "autumn"], 48),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 12)),
                 npc("npc_elder_wren", "Elder Wren", (5, 13), role="escort",
                     form="druid", hp=140, max_hp=140)],
        "enemies": [
            enemy("enemy_grove_skeleton_15", "Grove Skeleton", (16, 10), 52, 14,
                  form="skeleton"),
            enemy("enemy_grove_zombie_15", "Grove Zombie", (23, 16), 66, 16, form="zombie"),
            enemy("enemy_grove_ghost_15", "Grove Ghost", (27, 9), 54, 15, form="ghost",
                  dormant=True, leash_range=40.0, aggro_range=9.0),
            enemy("enemy_grove_necromancer_15", "Grove Necromancer", (29, 17), 72, 14,
                  range=4, form="necromancer", abilities=["shadow_bolt", "drain_life"],
                  resource=90, max_resource=90, dormant=True,
                  leash_range=40.0, aggro_range=9.0),
        ],
        "enemy_names_ru": {"enemy_grove_skeleton_15": "Скелет рощи",
                           "enemy_grove_zombie_15": "Зомби рощи",
                           "enemy_grove_ghost_15": "Призрак рощи",
                           "enemy_grove_necromancer_15": "Некромант рощи"},
        "extra_names": {"npc_elder_wren": ("Elder Wren", "Старейшина Рен")},
        "stages": ["briefing", "escort_wren"],
        "boss": "enemy_grove_necromancer_15",
        "rules": {"victory": "escort_arrives", "defeat": "protected_dies"},
        "mechanics": {
            "escort": {"unit_id": "npc_elder_wren",
                       "waypoints": [[12, 13], [21, 13], [28, 13], [32, 11]],
                       "start_radius": 5.0, "move_every_actions": 2},
            "waves": [{"id": "wave_grove_dead", "at_tick": 1500,
                       "unit_ids": ["enemy_grove_ghost_15",
                                    "enemy_grove_necromancer_15"]}],
        },
        "final_trigger": {"suffix": "arrived", "event": "escort_arrived",
                          "from_stage": "escort_wren", "source_id": "npc_elder_wren"},
    },
    {
        "number": 16, "id": "medicine_hamlet_16", "slug": "medicine_hamlet",
        "title_en": "Medicine for the Hamlet", "title_ru": "Лекарство для слободы",
        "size": (36, 26), "seed": 1616, "spawn": (3, 12), "party": PARTY_5,
        "dialogue_en": "Fever has the hamlet by the throat and Sana's herb chest is the only medicine within a day's walk. Walk her east to the houses — the road has grown teeth lately.",
        "dialogue_ru": "Лихорадка держит слободу за горло, а сундук трав Саны — единственное лекарство на день пути вокруг. Проведите её на восток к домам — у дороги в последнее время выросли зубы.",
        "roads": [(3, 13, 32, 13), (32, 13, 32, 10)],
        "terrain_rects": [("moss", 10, 16, 20, 24), ("dark_grass", 24, 0, 35, 8)],
        "blocked_rects": [(17, 5, 18, 9), (17, 17, 18, 21)],
        "props": [("house", 33, 9), ("house", 31, 9), ("well", 32, 11),
                  ("signpost", 11, 12), ("haystack", 8, 15)],
        "scatter": (["oak", "willow", "bush", "pine"], 44),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 12)),
                 npc("npc_herbalist_sana", "Sana the Herbalist", (5, 13),
                     role="escort", form="druid", hp=150, max_hp=150)],
        "enemies": [
            enemy("enemy_medicine_wolf_16", "Road Wolf", (16, 10), 52, 15, form="wolf"),
            enemy("enemy_medicine_spider_16", "Hedge Spider", (23, 16), 58, 16, form="spider"),
            enemy("enemy_medicine_archer_16", "Toll Archer", (27, 11), 54, 14, range=4),
            enemy("enemy_medicine_raider_16", "Toll Raider", (28, 14), 150, 24,
                  is_boss=True, grade=2),
            enemy("enemy_medicine_ghost_16", "Fever Ghost", (29, 17), 56, 16,
                  form="ghost", dormant=True, leash_range=40.0, aggro_range=9.0),
            enemy("enemy_medicine_zombie_16", "Fever Dead", (30, 8), 70, 17,
                  form="zombie", dormant=True, leash_range=40.0, aggro_range=9.0),
        ],
        "enemy_names_ru": {"enemy_medicine_wolf_16": "Дорожный волк",
                           "enemy_medicine_spider_16": "Паук изгороди",
                           "enemy_medicine_archer_16": "Лучник пошлины",
                           "enemy_medicine_raider_16": "Налётчик пошлины",
                           "enemy_medicine_ghost_16": "Призрак лихорадки",
                           "enemy_medicine_zombie_16": "Мертвец лихорадки"},
        "extra_names": {"npc_herbalist_sana": ("Sana the Herbalist", "Травница Сана")},
        "stages": ["briefing", "escort_sana"],
        "boss": "enemy_medicine_raider_16",
        "rules": {"victory": "escort_arrives", "defeat": "protected_dies"},
        "mechanics": {
            "escort": {"unit_id": "npc_herbalist_sana",
                       "waypoints": [[12, 13], [21, 13], [28, 13], [32, 12]],
                       "start_radius": 5.0, "move_every_actions": 2},
            "waves": [{"id": "wave_medicine_ambush", "at_tick": 1500,
                       "unit_ids": ["enemy_medicine_ghost_16",
                                    "enemy_medicine_zombie_16"]}],
        },
        "final_trigger": {"suffix": "arrived", "event": "escort_arrived",
                          "from_stage": "escort_sana", "source_id": "npc_herbalist_sana"},
    },
    {
        "number": 17, "id": "mire_guide_17", "slug": "mire_guide",
        "title_en": "The Guide Through the Mire", "title_ru": "Проводник через топи",
        "size": (38, 28), "seed": 1717, "spawn": (3, 14), "party": PARTY_5,
        "dialogue_en": "Petr knows the firm path through the mire by the smell of the water. Stay on his heels and keep him breathing — without him the swamp keeps us all.",
        "dialogue_ru": "Пётр знает твёрдую тропу через топи по запаху воды. Идите за ним по пятам и берегите его — без него болото оставит нас всех себе.",
        "roads": [(3, 15, 14, 15), (14, 15, 14, 8), (14, 8, 26, 8),
                  (26, 8, 26, 18), (26, 18, 34, 18)],
        "terrain_rects": [("swamp", 10, 3, 30, 24), ("moss", 31, 14, 37, 24)],
        "blocked_rects": [(18, 11, 20, 15), (8, 19, 10, 23), (30, 4, 32, 7)],
        "props": [("obelisk", 34, 17), ("campfire", 13, 14), ("signpost", 7, 14),
                  ("gravestone", 22, 20)],
        "scatter": (["dead_tree", "willow", "bush", "stump"], 46),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 14)),
                 npc("npc_guide_petr", "Petr the Guide", (5, 15),
                     role="escort", hp=160, max_hp=160)],
        "enemies": [
            enemy("enemy_mire_zombie_17", "Mire Dead", (14, 11), 66, 16, form="zombie"),
            enemy("enemy_mire_ghost_17", "Mire Ghost", (20, 7), 56, 16, form="ghost",
                  dormant=True, leash_range=40.0, aggro_range=9.0),
            enemy("enemy_mire_spider_17", "Mire Spider", (26, 14), 60, 17, form="spider"),
            enemy("enemy_mire_skeleton_17", "Mire Skeleton", (30, 19), 58, 15,
                  form="skeleton", dormant=True, leash_range=40.0, aggro_range=9.0),
            enemy("enemy_mire_necromancer_17", "Mire Necromancer", (33, 16), 170, 15,
                  is_boss=True, grade=2, range=4, form="necromancer",
                  abilities=["shadow_bolt", "drain_life"], resource=90, max_resource=90),
        ],
        "enemy_names_ru": {"enemy_mire_zombie_17": "Топкий мертвец",
                           "enemy_mire_ghost_17": "Топкий призрак",
                           "enemy_mire_spider_17": "Топкий паук",
                           "enemy_mire_skeleton_17": "Топкий скелет",
                           "enemy_mire_necromancer_17": "Топкий некромант"},
        "extra_names": {"npc_guide_petr": ("Petr the Guide", "Проводник Пётр")},
        "stages": ["briefing", "follow_guide"],
        "boss": "enemy_mire_necromancer_17",
        "rules": {"victory": "escort_arrives", "defeat": "protected_dies"},
        "mechanics": {
            "escort": {"unit_id": "npc_guide_petr",
                       "waypoints": [[14, 15], [14, 8], [26, 8], [26, 18], [34, 18]],
                       "start_radius": 5.0, "move_every_actions": 2},
            "waves": [{"id": "wave_mire_dead", "at_tick": 1800,
                       "unit_ids": ["enemy_mire_ghost_17",
                                    "enemy_mire_skeleton_17"]}],
        },
        "final_trigger": {"suffix": "arrived", "event": "escort_arrived",
                          "from_stage": "follow_guide", "source_id": "npc_guide_petr"},
    },
    {
        "number": 18, "id": "astrologer_18", "slug": "astrologer",
        "title_en": "The Astrologer", "title_ru": "Звездочёт",
        "size": (32, 26), "seed": 1818, "spawn": (14, 12), "party": PARTY_5,
        "dialogue_en": "Ivo read a falling star over his tower and something read it back. Hold the yard through the night waves until the starfall wraith shows itself.",
        "dialogue_ru": "Иво прочёл падающую звезду над своей башней — и что-то прочло её в ответ. Держите двор сквозь ночные волны, пока не покажется призрак звездопада.",
        "roads": [(2, 13, 29, 13), (15, 2, 15, 23)],
        "terrain_rects": [("stone", 11, 8, 20, 17), ("dark_grass", 0, 0, 9, 7),
                          ("dark_grass", 22, 18, 31, 25)],
        "blocked_rects": [],
        "props": [("tower", 15, 9), ("house", 12, 10), ("house", 19, 10),
                  ("well", 15, 14), ("obelisk", 17, 14), ("campfire", 13, 14)],
        "scatter": (["pine", "oak", "bush", "rock"], 42),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (16, 12)),
                 npc("npc_astrologer_ivo", "Ivo the Astrologer", (16, 10),
                     form="necromancer", hp=120, max_hp=120)],
        "enemies": [
            enemy("enemy_star_bat_a_18", "Night Bat", (4, 4), 40, 12, form="bat",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_bat_b_18", "Night Bat", (27, 4), 40, 12, form="bat",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_bat_c_18", "Night Bat", (4, 21), 40, 12, form="bat",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_bee_a_18", "Star Bee", (3, 12), 44, 13, form="bee",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_bee_b_18", "Star Bee", (28, 13), 44, 13, form="bee",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_bee_c_18", "Star Bee", (15, 3), 44, 13, form="bee",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_ghost_a_18", "Star Ghost", (25, 18), 58, 16, form="ghost",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_ghost_b_18", "Star Ghost", (29, 17), 58, 16, form="ghost",
                  dormant=True, leash_range=40.0, aggro_range=10.0),
            enemy("enemy_star_wraith_18", "Starfall Wraith", (28, 21), 175, 26,
                  is_boss=True, grade=2, range=4, form="ghost",
                  abilities=["shadow_bolt", "wither"], resource=90, max_resource=90,
                  dormant=True, leash_range=40.0, aggro_range=12.0),
        ],
        "enemy_names_ru": {"enemy_star_bat_a_18": "Ночная летучая мышь",
                           "enemy_star_bat_b_18": "Ночная летучая мышь",
                           "enemy_star_bat_c_18": "Ночная летучая мышь",
                           "enemy_star_bee_a_18": "Звёздная пчела",
                           "enemy_star_bee_b_18": "Звёздная пчела",
                           "enemy_star_bee_c_18": "Звёздная пчела",
                           "enemy_star_ghost_a_18": "Звёздный призрак",
                           "enemy_star_ghost_b_18": "Звёздный призрак",
                           "enemy_star_wraith_18": "Призрак звездопада"},
        "extra_names": {"npc_astrologer_ivo": ("Ivo the Astrologer", "Звездочёт Иво")},
        "stages": ["briefing", "hold_the_yard"],
        "boss": "enemy_star_wraith_18",
        "rules": {"victory": "survive_waves", "defeat": "no_living_heroes"},
        "mechanics": {"waves": [
            {"id": "wave_star_bats", "at_tick": 200,
             "unit_ids": ["enemy_star_bat_a_18", "enemy_star_bat_b_18",
                          "enemy_star_bat_c_18"]},
            {"id": "wave_star_bees", "at_tick": 1500,
             "unit_ids": ["enemy_star_bee_a_18", "enemy_star_bee_b_18",
                          "enemy_star_bee_c_18"]},
            {"id": "wave_star_wraith", "at_tick": 2800,
             "unit_ids": ["enemy_star_wraith_18", "enemy_star_ghost_a_18",
                          "enemy_star_ghost_b_18"]},
        ]},
    },
    {
        "number": 19, "id": "amulet_riddle_19", "slug": "amulet_riddle",
        "title_en": "The Amulet Riddle", "title_ru": "Загадка амулета",
        "size": (36, 28), "seed": 1919, "spawn": (3, 14), "party": PARTY_5,
        "dialogue_en": "The riddle says the amulet sleeps behind a gate that only opens for the patient. Pull the lever, walk the ruin, and take it from its guardian.",
        "dialogue_ru": "Загадка гласит: амулет спит за воротами, что открываются только терпеливым. Тяните рычаг, пройдите руину и отнимите его у стража.",
        "roads": [(3, 14, 32, 14)],
        "terrain_rects": [("stone", 18, 0, 35, 27), ("moss", 6, 20, 13, 26)],
        "blocked_rects": [(17, 0, 17, 12), (17, 16, 17, 27),
                          (24, 6, 25, 7), (24, 20, 25, 21)],
        "props": [("ruin_pillar", 20, 11), ("ruin_pillar", 20, 17),
                  ("obelisk", 30, 10), ("chest", 32, 14), ("gravestone", 28, 20),
                  ("crystal", 31, 18)],
        "scatter": (["dead_tree", "rock", "bush", "stump"], 38),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 14)),
                 npc("npc_amulet_lever", "Ruin Gate Lever", (15, 13),
                     role="lever", form="lever", hp=999, max_hp=999)],
        "enemies": [
            enemy("enemy_amulet_cultist_19", "Amulet Cultist", (22, 11), 62, 14,
                  range=4, form="necromancer",
                  abilities=["shadow_bolt", "stone_curse"], resource=80, max_resource=80),
            enemy("enemy_amulet_blade_19", "Amulet Blade", (25, 16), 72, 18),
            enemy("enemy_amulet_spider_19", "Ruin Spider", (28, 12), 60, 16, form="spider"),
            enemy("enemy_amulet_guardian_19", "Amulet Guardian", (31, 14), 205, 29,
                  is_boss=True, grade=2, form="ogre"),
        ],
        "enemy_names_ru": {"enemy_amulet_cultist_19": "Культист амулета",
                           "enemy_amulet_blade_19": "Клинок амулета",
                           "enemy_amulet_spider_19": "Паук руины",
                           "enemy_amulet_guardian_19": "Страж амулета"},
        "extra_names": {"npc_amulet_lever": ("Ruin Gate Lever", "Рычаг ворот руины")},
        "stages": ["briefing", "open_gate", "claim_amulet"],
        "boss": "enemy_amulet_guardian_19",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
        "mechanics": {"gates": [{"id": "gate_amulet", "cell": [17, 14],
                                 "lever_id": "npc_amulet_lever", "open": False}]},
        "extra_triggers": [
            {"suffix": "lever", "event": "interaction", "from_stage": "open_gate",
             "to_stage": "claim_amulet", "source_id": "npc_amulet_lever",
             "action": "open_gate", "gate_id": "gate_amulet"},
        ],
        "treasure_chests": [{"cell": [32, 14]}],
    },
    {
        "number": 20, "id": "oracle_20", "slug": "oracle",
        "title_en": "The Oracle", "title_ru": "Оракул",
        "size": (36, 28), "seed": 2020, "spawn": (3, 14), "party": PARTY_5,
        "dialogue_en": "The oracle's keeper sells prophecies to the dead and charges the living double. Clear the shrine road and ask your question over his silence.",
        "dialogue_ru": "Хранитель оракула продаёт пророчества мёртвым, а с живых берёт вдвое. Расчистите дорогу к святилищу и задайте свой вопрос над его молчанием.",
        "roads": [(3, 14, 30, 14), (30, 14, 30, 9)],
        "terrain_rects": [("dark_grass", 22, 0, 35, 10), ("moss", 10, 18, 20, 26),
                          ("swamp", 24, 18, 32, 25)],
        "blocked_rects": [(16, 4, 17, 9), (16, 19, 17, 24)],
        "props": [("obelisk", 31, 8), ("tower", 33, 10), ("campfire", 29, 12),
                  ("signpost", 10, 13), ("chest", 34, 14)],
        "scatter": (["pine", "dead_tree", "bush", "rock"], 44),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 14))],
        "enemies": [
            enemy("enemy_oracle_skeleton_20", "Shrine Skeleton", (18, 13), 60, 15,
                  form="skeleton", patrol=[[18, 13], [22, 13], [22, 16], [18, 16]]),
            enemy("enemy_oracle_ghost_20", "Shrine Ghost", (24, 10), 58, 16, form="ghost"),
            enemy("enemy_oracle_cultist_20", "Oracle Cultist", (27, 17), 68, 14,
                  range=4, form="necromancer",
                  abilities=["shadow_bolt", "drain_life"], resource=80, max_resource=80),
            enemy("enemy_oracle_zombie_20", "Shrine Dead", (29, 20), 72, 17,
                  form="zombie", dormant=True, leash_range=40.0, aggro_range=9.0),
            enemy("enemy_oracle_skeleton_b_20", "Shrine Skeleton", (32, 16), 62, 15,
                  form="skeleton", dormant=True, leash_range=40.0, aggro_range=9.0),
            enemy("enemy_oracle_keeper_20", "Keeper of the Oracle", (31, 11), 185, 16,
                  is_boss=True, grade=2, range=4, form="necromancer",
                  abilities=["shadow_bolt", "wither", "stone_curse"],
                  resource=110, max_resource=110),
        ],
        "enemy_names_ru": {"enemy_oracle_skeleton_20": "Скелет святилища",
                           "enemy_oracle_ghost_20": "Призрак святилища",
                           "enemy_oracle_cultist_20": "Культист оракула",
                           "enemy_oracle_zombie_20": "Мертвец святилища",
                           "enemy_oracle_skeleton_b_20": "Скелет святилища",
                           "enemy_oracle_keeper_20": "Хранитель оракула"},
        "stages": ["briefing", "clear_the_shrine"],
        "boss": "enemy_oracle_keeper_20",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
        "mechanics": {"waves": [{"id": "wave_oracle_dead", "at_tick": 1600,
                                 "unit_ids": ["enemy_oracle_zombie_20",
                                              "enemy_oracle_skeleton_b_20"]}]},
        "treasure_chests": [{"cell": [34, 14]}],
    },
    {
        "number": 21, "id": "sword_chase_21", "slug": "sword_chase",
        "title_en": "The Sword Chase", "title_ru": "Погоня за мечом",
        "size": (38, 26), "seed": 2121, "spawn": (3, 12), "party": PARTY_5,
        "dialogue_en": "The thief has the captain's sword and a head start, and he runs the old toll loop like he owns it. Cut across, corner him, and bring the blade home.",
        "dialogue_ru": "У вора меч капитана и фора, а он бежит по старой пошлиной петле, будто она его собственная. Срежьте путь, загоните его в угол и верните клинок домой.",
        "roads": [(3, 13, 34, 13), (34, 13, 34, 6), (34, 6, 18, 6)],
        "terrain_rects": [("sand", 22, 15, 34, 24), ("dark_grass", 0, 0, 12, 7)],
        "blocked_rects": [(14, 16, 15, 21), (24, 9, 25, 11)],
        "props": [("house", 35, 12), ("signpost", 10, 12), ("campfire", 20, 14),
                  ("chest", 36, 6), ("haystack", 8, 16)],
        "scatter": (["oak", "pine", "bush", "rock"], 42),
        "npcs": [npc("npc_tamsin", "Tamsin the Guide", (6, 12))],
        "enemies": [
            enemy("enemy_sword_archer_21", "Thief's Archer", (18, 11), 56, 14, range=4),
            enemy("enemy_sword_blade_21", "Thief's Blade", (26, 15), 74, 18),
            enemy("enemy_sword_wolf_21", "Thief's Wolf", (30, 9), 54, 15, form="wolf"),
            enemy("enemy_sword_thief_21", "The Sword Thief", (32, 13), 195, 28,
                  is_boss=True, grade=2,
                  patrol=[[32, 13], [34, 8], [28, 6], [20, 6], [20, 11], [26, 13]]),
        ],
        "enemy_names_ru": {"enemy_sword_archer_21": "Лучник вора",
                           "enemy_sword_blade_21": "Клинок вора",
                           "enemy_sword_wolf_21": "Волк вора",
                           "enemy_sword_thief_21": "Вор меча"},
        "stages": ["briefing", "corner_the_thief"],
        "boss": "enemy_sword_thief_21",
        "rules": {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes"},
        "treasure_chests": [{"cell": [36, 6]}],
    },
]


def main():
    base = json.loads((FIXTURES / "mission_08.json").read_text(encoding="utf-8"))
    abilities = base["abilities"]
    effects = base["effects"]
    csv_rows = []
    for spec in MISSIONS:
        units = [hero(h, spec["spawn"]) for h in spec["party"]]
        units += spec["npcs"] + spec["enemies"]
        triggers = [trigger(spec, "briefing", "interaction",
                            spec["stages"][0], spec["stages"][1],
                            source_id="npc_tamsin")]
        for extra in spec.get("extra_triggers", []):
            extra = dict(extra)
            suffix = extra.pop("suffix")
            event = extra.pop("event")
            from_stage = extra.pop("from_stage")
            to_stage = extra.pop("to_stage")
            triggers.append(trigger(spec, suffix, event, from_stage, to_stage, **extra))
        final = spec.get("final_trigger")
        if final:
            triggers.append(trigger(spec, final["suffix"], final["event"],
                                    final["from_stage"], "complete",
                                    source_id=final["source_id"]))
        else:
            triggers.append(trigger(spec, "boss", "enemy_defeated",
                                    spec["stages"][-1], "complete",
                                    target_id=spec["boss"]))
        keys = {f"quest.{spec['slug']}.title", f"dialogue.tamsin.{spec['slug']}",
                "status.chilled"}
        keys.update(u["name_key"] for u in units)
        keys.update(a["name_key"] for a in abilities)
        if spec["number"] == 11:
            keys.update({"dialogue.joining.mira.1", "dialogue.joining.mira.2",
                         "dialogue.joining.mira.3"})
        data = {
            "id": spec["id"],
            "title": spec["title_en"],
            "description": spec["dialogue_en"],
            "boss_unit_id": spec["boss"],
            "map": build_map(spec, units),
            "units": units,
            "party": spec["party"],
            "abilities": abilities,
            "effects": effects,
            "dialogues": [{"id": f"dialogue_tamsin_{spec['slug']}",
                           "speaker_id": "npc_tamsin",
                           "text_key": f"dialogue.tamsin.{spec['slug']}",
                           "text": spec["dialogue_en"]}],
            "quests": [quest(spec)],
            "triggers": triggers,
            "items": [], "shop_stock": [], "starting_inventory": [],
            "localization_keys": sorted(keys),
            "mission_rules": {**spec["rules"],
                              "reward_id": f"reward_{spec['id']}"},
        }
        if spec.get("mechanics"):
            data["mechanics"] = spec["mechanics"]
        if spec.get("treasure_chests"):
            data["treasure_chests"] = spec["treasure_chests"]
        out = FIXTURES / f"mission_{spec['number']:02d}.json"
        out.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n",
                       encoding="utf-8")
        csv_rows.append((f"quest.{spec['slug']}.title",
                         spec["title_en"], spec["title_ru"]))
        csv_rows.append((f"dialogue.tamsin.{spec['slug']}",
                         spec["dialogue_en"], spec["dialogue_ru"]))
        for unit_id, name_ru in spec["enemy_names_ru"].items():
            name_en = next(u["name"] for u in spec["enemies"] if u["id"] == unit_id)
            csv_rows.append((f"unit.{unit_id}.name", name_en, name_ru))
        for unit_id, (name_en, name_ru) in spec.get("extra_names", {}).items():
            csv_rows.append((f"unit.{unit_id}.name", name_en, name_ru))
        print(f"wrote {out.name}: {spec['id']} party={len(spec['party'])} "
              f"enemies={len(spec['enemies'])}")
    existing = {row["keys"] for row in csv.DictReader(CSV_PATH.open(encoding="utf-8"))}
    added = 0
    with CSV_PATH.open("a", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        for key, en, ru in csv_rows:
            if key not in existing:
                writer.writerow([key, en, ru])
                added += 1
    print(f"localization rows added: {added}")


if __name__ == "__main__":
    main()
