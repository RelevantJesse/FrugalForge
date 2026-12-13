#!/usr/bin/env python3
"""
Build WoW Forever (1.60.1 / wowf) static profession data for FrugalForge.

Sources:
  1. Official WoW Forever DB2 tables exported from wago.tools (build 1.60.1.71346):
     SkillLine.csv, SkillLineAbility.csv, SpellName.csv, SpellReagents.csv,
     SpellEffect.csv, SpellCooldowns.csv, ItemSparse.csv
  2. MIT-licensed WhatsTraining Camelot (WoW Forever) recipe metadata
     (obtainable recipe whitelist, learn skill requirements, sources, pattern item IDs,
     faction / reputation / merchantFavor / BoP flags).

Outputs:
  - FrugalForge/FrugalForge_Data_Forever.lua
  - FrugalForge/FrugalForge_Data_Producers_Forever.lua
"""

import argparse
import csv
import math
import os
import re
import sys

PROFESSIONS = [
    (171, "Alchemy", "Alchemy.lua"),
    (164, "Blacksmithing", "Blacksmithing.lua"),
    (185, "Cooking", "Cooking.lua"),
    (333, "Enchanting", "Enchanting.lua"),
    (202, "Engineering", "Engineering.lua"),
    (129, "First Aid", "FirstAid.lua"),
    (165, "Leatherworking", "Leatherworking.lua"),
    (197, "Tailoring", "Tailoring.lua"),
]

MINING_PROF = (186, "Mining", "Mining.lua")


def lua_escape(s: str) -> str:
    return (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", "")
        .replace("\n", " ")
    )


def slugify(name: str, spell_id: int) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return s or f"spell-{spell_id}"


def parse_wt_file(path: str):
    """Parse MIT-licensed WhatsTraining Camelot recipe Lua table."""
    if not os.path.exists(path):
        return []
    txt = open(path, encoding="utf-8").read()
    entries = []
    # Each recipe entry is a single-line `{ spell = ..., ... },` inside ns.Recipes[...]
    for line in txt.splitlines():
        line = line.strip()
        if not line.startswith("{") or "spell =" not in line:
            continue
        m_spell = re.search(r"\bspell\s*=\s*(\d+)", line)
        if not m_spell:
            continue
        # Skip profession rank upgrades (Journeyman / Expert / Artisan)
        if re.search(r'\brank\s*=\s*"', line):
            continue
        spell_id = int(m_spell.group(1))
        m_skill = re.search(r"\bskill\s*=\s*(\d+)", line)
        m_creates = re.search(r"\bcreates\s*=\s*(\d+)", line)
        m_count = re.search(r"\bcount\s*=\s*(\d+)", line)
        m_teach = re.search(r"\bteach\s*=\s*(\d+)", line)
        m_cost = re.search(r"\bcost\s*=\s*(\d+)", line)
        m_faction = re.search(r'\bfaction\s*=\s*"([^"]+)"', line)
        m_src_faction = re.search(r'\bsourceFaction\s*=\s*"([^"]+)"', line)
        m_bound = re.search(r"\bbound\s*=\s*(true|false)", line)
        has_rep = "reputation =" in line
        has_favor = "merchantFavor =" in line
        auto_learned = "autoLearned = true" in line
        m_src = re.search(r"\bsource\s*=\s*\{([^}]*)\}", line)
        sources = []
        if m_src:
            sources = re.findall(r'"([^"]+)"', m_src.group(1))

        entries.append(
            {
                "spell": spell_id,
                "skill": int(m_skill.group(1)) if m_skill else 1,
                "creates": int(m_creates.group(1)) if m_creates else None,
                "count": int(m_count.group(1)) if m_count else None,
                "teach": int(m_teach.group(1)) if m_teach else None,
                "cost": int(m_cost.group(1)) if m_cost else None,
                "faction": m_faction.group(1) if m_faction else (m_src_faction.group(1) if m_src_faction else None),
                "bound": (m_bound.group(1) == "true") if m_bound else False,
                "has_rep": has_rep,
                "has_favor": has_favor,
                "auto_learned": auto_learned,
                "sources": sources,
            }
        )
    return entries


def load_db2(db2_dir: str):
    spell_names = {}
    with open(os.path.join(db2_dir, "SpellName.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            spell_names[int(r["ID"])] = r["Name_lang"]

    sla_by_prof_spell = {}
    with open(os.path.join(db2_dir, "SkillLineAbility.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            sl = int(r["SkillLine"] or 0)
            sp = int(r["Spell"] or 0)
            if sl and sp:
                # Prefer row with higher TrivialSkillLineRankHigh if duplicate exists
                key = (sl, sp)
                high = int(r["TrivialSkillLineRankHigh"] or 0)
                low = int(r["TrivialSkillLineRankLow"] or 0)
                min_r = int(r["MinSkillLineRank"] or 0)
                num_up = int(r["NumSkillUps"] or 1)
                prev = sla_by_prof_spell.get(key)
                if not prev or high > prev["high"]:
                    sla_by_prof_spell[key] = {
                        "low": low,
                        "high": high,
                        "min_rank": min_r,
                        "num_skillups": max(1, num_up),
                    }

    reagents_by_spell = {}
    with open(os.path.join(db2_dir, "SpellReagents.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            sp = int(r["SpellID"] or 0)
            if not sp:
                continue
            regs = []
            for i in range(8):
                rid = int(r.get(f"Reagent_{i}") or 0)
                cnt = int(r.get(f"ReagentCount_{i}") or 0)
                if rid > 0 and cnt > 0:
                    regs.append((rid, cnt))
            if regs:
                reagents_by_spell[sp] = regs

    creates_by_spell = {}
    with open(os.path.join(db2_dir, "SpellEffect.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r.get("Effect") != "24":  # SPELL_EFFECT_CREATE_ITEM
                continue
            sp = int(r["SpellID"] or 0)
            item_id = int(r.get("EffectItemType") or 0)
            if sp and item_id > 0:
                try:
                    qty = int(round(float(r.get("EffectBasePointsF") or 1)))
                except ValueError:
                    qty = 1
                if qty < 1:
                    qty = 1
                creates_by_spell[sp] = (item_id, qty)

    cooldown_by_spell = {}
    cd_path = os.path.join(db2_dir, "SpellCooldowns.csv")
    if os.path.exists(cd_path):
        with open(cd_path, encoding="utf-8") as f:
            for r in csv.DictReader(f):
                sp = int(r["SpellID"] or 0)
                if not sp:
                    continue
                rec = int(r.get("RecoveryTime") or 0)
                cat = int(r.get("CategoryRecoveryTime") or 0)
                ms = max(rec, cat)
                if ms >= 600_000:  # >= 10 minutes
                    sec = ms // 1000
                    if sec > cooldown_by_spell.get(sp, 0):
                        cooldown_by_spell[sp] = sec

    items_by_id = {}
    with open(os.path.join(db2_dir, "ItemSparse.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            iid = int(r["ID"] or 0)
            if not iid:
                continue
            items_by_id[iid] = {
                "name": r.get("Display_lang") or "",
                "buy_price": int(r.get("BuyPrice") or 0),
                "sell_price": int(r.get("SellPrice") or 0),
                "quality": int(r.get("OverallQualityID") or 1),
                "bonding": int(r.get("Bonding") or 0),
            }

    return {
        "spell_names": spell_names,
        "sla": sla_by_prof_spell,
        "reagents": reagents_by_spell,
        "creates": creates_by_spell,
        "cooldowns": cooldown_by_spell,
        "items": items_by_id,
    }


def compute_bands(min_skill: int, low: int, high: int):
    """
    Convert WoW DB2 TrivialSkillLineRankLow / High into FrugalForge's inclusive
    orangeUntil / yellowUntil / greenUntil / grayAt bounds.

    WoW client difficulty rules at player skill S:
      S < low                  -> optimal (orange)
      low <= S < mid           -> medium  (yellow), mid = floor((low + high) / 2)
      mid <= S < high          -> easy    (green)
      S >= high                -> trivial (gray)

    FrugalForge chanceForSkill(S):
      S <= orangeUntil         -> orange
      orangeUntil < S <= yellowUntil -> yellow
      yellowUntil < S <= greenUntil  -> green
      S >= grayAt              -> gray (0)
    """
    if high <= 0:
        return None
    if low <= 0:
        low = min_skill
    if low > high:
        low = high
    mid = (low + high) // 2
    gray_at = high
    green_until = max(0, gray_at - 1)
    yellow_until = max(0, mid - 1)
    orange_until = max(0, low - 1)
    if yellow_until > green_until:
        yellow_until = green_until
    if orange_until > yellow_until:
        orange_until = yellow_until
    return orange_until, yellow_until, green_until, gray_at


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db2-dir", required=True)
    ap.add_argument("--wt-dir", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--build", default="1.60.1.71346")
    args = ap.parse_args()

    db = load_db2(args.db2_dir)
    referenced_items = {}

    def ref_item(iid: int):
        if iid and iid > 0 and iid not in referenced_items:
            info = db["items"].get(iid)
            if info and info["name"]:
                referenced_items[iid] = info["name"]

    professions_out = []
    # Track all crafted items across professions + mining so we can build Producers
    all_producers = {}  # outputItemId -> list of candidate producer dicts
    all_used_reagent_ids = set()

    for prof_id, prof_name, wt_file in PROFESSIONS:
        wt_entries = parse_wt_file(os.path.join(args.wt_dir, wt_file))
        seen_slugs = {}
        recipes_out = []

        for e in wt_entries:
            sp = e["spell"]
            sla = db["sla"].get((prof_id, sp))
            if not sla:
                continue
            regs = db["reagents"].get(sp)
            if not regs:
                continue
            name = db["spell_names"].get(sp)
            if not name:
                continue

            min_skill = e["skill"] if e["skill"] > 0 else max(1, sla["min_rank"])
            bands = compute_bands(min_skill, sla["low"], sla["high"])
            if not bands:
                continue
            orange_until, yellow_until, green_until, gray_at = bands
            if gray_at <= min_skill:
                # Always gray at learn skill (not a leveling recipe), still may be producer
                pass

            creates_id, creates_qty = db["creates"].get(sp, (None, 1))
            if not creates_id and e["creates"]:
                creates_id = e["creates"]
            if e["count"] and e["count"] > 0:
                creates_qty = e["count"]

            sources = set(e["sources"])
            is_rep_or_favor = e["has_rep"] or e["has_favor"]
            is_default_known = (len(sources) == 0 and not e["teach"] and not is_rep_or_favor)
            is_trainer = (
                ("trainer" in sources or e["auto_learned"] or is_default_known)
                and not is_rep_or_favor
                and not ("quest" in sources and "trainer" not in sources)
            )
            # Note: quest+trainer faction banner recipes require quest first; treat as non-trainer if quest-gated
            if "quest" in sources and "trainer" in sources and min_skill == 20 and "Banner" in name:
                is_trainer = False

            recipe_item_id = e["teach"]
            recipe_vendor_price = None
            if (
                not is_trainer
                and "vendor" in sources
                and recipe_item_id
                and not is_rep_or_favor
                and not e["bound"]
            ):
                pinfo = db["items"].get(recipe_item_id)
                if pinfo and pinfo["buy_price"] > 0:
                    recipe_vendor_price = pinfo["buy_price"]

            slug = slugify(name, sp)
            if slug in seen_slugs:
                slug = f"{slug}-{sp}"
            seen_slugs[slug] = True

            for rid, _ in regs:
                ref_item(rid)
                all_used_reagent_ids.add(rid)
            if creates_id:
                ref_item(creates_id)
            if recipe_item_id:
                ref_item(recipe_item_id)

            rec = {
                "recipeId": slug,
                "spellId": sp,
                "professionId": prof_id,
                "name": name,
                "createsItemId": creates_id,
                "createsQuantity": creates_qty if creates_id else None,
                "learnedByTrainer": is_trainer,
                "recipeItemId": recipe_item_id if not is_trainer else None,
                "recipeVendorPrice": recipe_vendor_price,
                "faction": e["faction"],
                "minSkill": min_skill,
                "orangeUntil": orange_until,
                "yellowUntil": yellow_until,
                "greenUntil": green_until,
                "grayAt": gray_at,
                "cooldownSeconds": db["cooldowns"].get(sp),
                "reagents": regs,
            }
            recipes_out.append(rec)

            # Candidate intermediate producer (skip cooldown / rep / non-trainer / multi-step armor)
            if creates_id and is_trainer and not rec["cooldownSeconds"]:
                all_producers.setdefault(creates_id, []).append(
                    {
                        "outputItemId": creates_id,
                        "outputQty": creates_qty or 1,
                        "reagents": regs,
                        "minSkill": min_skill,
                        "profId": prof_id,
                    }
                )

        # Sort cleanly by minSkill, then name
        recipes_out.sort(key=lambda r: (r["minSkill"], r["name"], r["spellId"]))
        professions_out.append((prof_id, prof_name, recipes_out))
        print(f"Built {prof_name:16s}: {len(recipes_out):4d} recipes")

    # Add Mining (Smelting) recipes as producers
    mining_wt = parse_wt_file(os.path.join(args.wt_dir, MINING_PROF[2]))
    mining_count = 0
    for e in mining_wt:
        sp = e["spell"]
        regs = db["reagents"].get(sp)
        if not regs:
            continue
        creates_id, creates_qty = db["creates"].get(sp, (None, 1))
        if not creates_id and e["creates"]:
            creates_id = e["creates"]
        if e["count"] and e["count"] > 0:
            creates_qty = e["count"]
        if not creates_id:
            continue
        for rid, _ in regs:
            ref_item(rid)
        ref_item(creates_id)
        all_producers.setdefault(creates_id, []).append(
            {
                "outputItemId": creates_id,
                "outputQty": creates_qty or 1,
                "reagents": regs,
                "minSkill": e["skill"],
                "profId": 186,
            }
        )
        mining_count += 1
    print(f"Built Mining producers : {mining_count:4d} smelting recipes")

    # Keep only producers whose output is either a Mining smelt OR used as a reagent in at least one recipe
    producers_out = []
    for out_id, cands in sorted(all_producers.items()):
        cands.sort(key=lambda c: (0 if c["profId"] == 186 else 1, c["minSkill"]))
        best = cands[0]
        if best["profId"] == 186 or out_id in all_used_reagent_ids:
            producers_out.append(best)
    print(f"Total Forever producers: {len(producers_out):4d} intermediate/smelt recipes")

    # Write FrugalForge_Data_Forever.lua
    data_path = os.path.join(args.out_dir, "FrugalForge_Data_Forever.lua")
    with open(data_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(f"-- Auto-generated from WoW Forever DB2 ({args.build}) + WhatsTraining Camelot metadata (MIT)\n")
        f.write("FrugalForgeData_Forever = {\n")
        f.write(f'  build = "{args.build}",\n')
        f.write("  professions = {\n")
        for prof_id, prof_name, recipes in professions_out:
            f.write("    {\n")
            f.write(f"      professionId = {prof_id},\n")
            f.write(f'      name = "{lua_escape(prof_name)}",\n')
            f.write("      recipes = {\n")
            for r in recipes:
                f.write("        {\n")
                f.write(f'          recipeId = "{lua_escape(r["recipeId"])}",\n')
                f.write(f'          spellId = {r["spellId"]},\n')
                f.write(f'          professionId = {r["professionId"]},\n')
                f.write(f'          name = "{lua_escape(r["name"])}",\n')
                if r["createsItemId"]:
                    f.write(f'          createsItemId = {r["createsItemId"]},\n')
                    f.write(f'          createsQuantity = {r["createsQuantity"] or 1},\n')
                f.write(f'          learnedByTrainer = {"true" if r["learnedByTrainer"] else "false"},\n')
                if r["recipeItemId"]:
                    f.write(f'          recipeItemId = {r["recipeItemId"]},\n')
                if r["recipeVendorPrice"]:
                    f.write(f'          recipeVendorPrice = {r["recipeVendorPrice"]},\n')
                if r["faction"]:
                    f.write(f'          faction = "{lua_escape(r["faction"])}",\n')
                if r["cooldownSeconds"]:
                    f.write(f'          cooldownSeconds = {r["cooldownSeconds"]},\n')
                f.write(f'          minSkill = {r["minSkill"]},\n')
                f.write(f'          orangeUntil = {r["orangeUntil"]},\n')
                f.write(f'          yellowUntil = {r["yellowUntil"]},\n')
                f.write(f'          greenUntil = {r["greenUntil"]},\n')
                f.write(f'          grayAt = {r["grayAt"]},\n')
                f.write("          reagents = {\n")
                for rid, qty in r["reagents"]:
                    f.write(f"            {{ itemId = {rid}, qty = {qty} }},\n")
                f.write("          },\n")
                f.write("        },\n")
            f.write("      },\n")
            f.write("    },\n")
        f.write("  },\n")
        f.write("  items = {\n")
        for iid in sorted(referenced_items.keys()):
            f.write(f'    [{iid}] = "{lua_escape(referenced_items[iid])}",\n')
        f.write("  },\n")
        f.write("}\n")

    # Write FrugalForge_Data_Producers_Forever.lua
    prod_path = os.path.join(args.out_dir, "FrugalForge_Data_Producers_Forever.lua")
    with open(prod_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(f"-- Auto-generated WoW Forever ({args.build}) intermediate & smelting producers\n")
        f.write("FrugalForgeProducers_Forever = {\n")
        for p in producers_out:
            f.write("  {\n")
            f.write(f'    outputItemId = {p["outputItemId"]},\n')
            f.write(f'    outputQty = {p["outputQty"]},\n')
            f.write("    reagents = {\n")
            for rid, qty in p["reagents"]:
                f.write(f"      {{ itemId = {rid}, qty = {qty} }},\n")
            f.write("    },\n")
            f.write("  },\n")
        f.write("}\n")

    print(f"Wrote {data_path} ({os.path.getsize(data_path):,} bytes)")
    print(f"Wrote {prod_path} ({os.path.getsize(prod_path):,} bytes)")


if __name__ == "__main__":
    main()
