"""Run: python3 -m unittest discover -s tools/importer"""
import datetime as dt
import json
import subprocess
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from parsing import (exercise_key, one_rm_lift, parse_effort, parse_pct_1rm, parse_reps,  # noqa: E402
                     parse_rest, parse_sets, split_exercise_label)
from import_programs import macro_timing  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
GEN = ROOT / "Resources" / "Generated"


class RepParsing(unittest.TestCase):
    def test_date_corruption_is_repaired_and_flagged(self):
        for d, lo, hi in [((2021, 4, 6), 4, 6), ((2021, 12, 15), 12, 15), ((2021, 8, 10), 8, 10),
                          ((2021, 10, 12), 10, 12), ((2021, 6, 8), 6, 8)]:
            r = parse_reps(dt.datetime(*d))
            self.assertEqual((r["kind"], r["min"], r["max"]), ("range", lo, hi))
            self.assertIn("repairedFrom", r)
            self.assertNotIn("UNEXPECTED", r["repairedFrom"])

    def test_unexpected_dates_are_marked(self):
        self.assertIn("UNEXPECTED", parse_reps(dt.datetime(2022, 12, 15))["repairedFrom"])
        self.assertIn("UNEXPECTED", parse_reps(dt.datetime(2021, 6, 4))["repairedFrom"])

    def test_scheme_kinds(self):
        cases = {
            9: ("fixed", {"reps": 9}), 6.0: ("fixed", {"reps": 6}), "10": ("fixed", {"reps": 10}),
            "10-12": ("range", {"min": 10, "max": 12}),
            "11,9,7,5": ("perSet", {"reps": [11, 9, 7, 5]}),
            "10+": ("plus", {"reps": 10}),
            '"AMRAP"': ("amrap", {}), "FAILURE": ("amrap", {}),
            "10/15": ("segments", {"reps": [10, 15]}), "7/7/7": ("segments", {"reps": [7, 7, 7]}),
            "8-10(+4+4)": ("restPause", {"min": 8, "max": 10, "extras": [4, 4]}),
            "10(+3+3+3)": ("restPause", {"min": 10, "max": 10, "extras": [3, 3, 3]}),
            "20sec": ("duration", {"minSec": 20, "maxSec": 20}), "20-40 sec": ("duration", {"minSec": 20, "maxSec": 40}),
            "45 s": ("duration", {"minSec": 45, "maxSec": 45}), "20s": ("duration", {"minSec": 20, "maxSec": 20}),
            "30 m": ("distance", {"minM": 30, "maxM": 30}), "30-40 m": ("distance", {"minM": 30, "maxM": 40}),
        }
        for raw, (kind, fields) in cases.items():
            r = parse_reps(raw)
            self.assertEqual(r["kind"], kind, raw)
            for k, v in fields.items():
                self.assertEqual(r[k], v, raw)

    def test_each_side(self):
        for raw in ("8 each side", "10-12each", "8each"):
            self.assertTrue(parse_reps(raw)["perSide"], raw)
        self.assertEqual(parse_reps("8-10 each side")["max"], 10)
        self.assertFalse(parse_reps("10-12")["perSide"])

    def test_unknown_is_never_guessed(self):
        self.assertEqual(parse_reps("lots")["kind"], "unknown")
        self.assertEqual(parse_reps("12-8")["kind"], "unknown")


class OtherCells(unittest.TestCase):
    def test_sets(self):
        self.assertEqual(parse_sets(3.0)["count"], 3)
        self.assertEqual(parse_sets("2each"), {"raw": "2each", "count": 2, "perSide": True})
        self.assertIsNone(parse_sets(None)["count"])

    def test_rest(self):
        self.assertEqual(parse_rest("3min")["minSec"], 180)
        self.assertEqual((parse_rest("3-4 min")["minSec"], parse_rest("3-4 min")["maxSec"]), (180, 240))
        self.assertEqual(parse_rest("60sec")["maxSec"], 60)
        self.assertEqual(parse_rest("3MIN")["maxSec"], 180)
        self.assertEqual(parse_rest("0 min")["maxSec"], 0)
        self.assertIsNone(parse_rest(None))
        self.assertIsNone(parse_rest("N/A")["minSec"])

    def test_effort(self):
        self.assertEqual(parse_effort("6-7", "rpe")["max"], 7)
        self.assertEqual(parse_effort("1", "rir")["min"], 1)
        self.assertIsNone(parse_effort("N/A", "rir"))

    def test_pct(self):
        self.assertEqual(parse_pct_1rm("82.5-87.5% ")["min"], 0.825)
        self.assertEqual(parse_pct_1rm(0.8)["max"], 0.8)
        self.assertIsNone(parse_pct_1rm("N/A"))

    def test_labels(self):
        p = split_exercise_label("A1: Hammer curl")
        self.assertEqual((p["name"], p["supersetGroup"], p["supersetOrder"]), ("Hammer curl", "A", 1))
        p = split_exercise_label("Front squat [or box squat]")
        self.assertEqual((p["name"], p["alternatives"]), ("Front squat", ["box squat"]))
        self.assertEqual(exercise_key("  Goblet   SQUAT "), "goblet squat")

    def test_one_rm_mapping(self):
        self.assertEqual(one_rm_lift("Pin squat"), "squat")
        self.assertEqual(one_rm_lift('6" Block pull (Deadlift)'), "deadlift")
        self.assertEqual(one_rm_lift("Barbell overhead press"), "ohp")
        self.assertEqual(one_rm_lift("Pause barbell bench press"), "bench")
        self.assertIsNone(one_rm_lift("Hack squat machine row".replace("squat", "")))


class MacroTiming(unittest.TestCase):
    def test_reproduces_workbook(self):
        meals = ["Pre-Training", "Post-Training", "Breakfast", "Lunch", "Dinner"]
        out = macro_timing({"protein": 125, "carbs": 125, "fat": 125, "fibre": 29.75}, 0.65, 0.15, meals)
        self.assertAlmostEqual(out[0]["kcal"], 346.875)
        self.assertAlmostEqual(out[0]["carbs"], 40.625)
        self.assertAlmostEqual(out[2]["fat"], 35.4166667, places=5)
        self.assertAlmostEqual(sum(m["kcal"] for m in out), 2125)

    def test_rest_day_splits_evenly(self):
        out = macro_timing({"protein": 125, "carbs": 125, "fat": 125, "fibre": 29.75}, 0.65, 0.15,
                           ["Breakfast", "Lunch", "Dinner"])
        self.assertAlmostEqual(out[0]["kcal"], 708.3333333, places=5)


class GeneratedOutput(unittest.TestCase):
    """Whole-file checks against the real workbooks (regenerates first)."""

    @classmethod
    def setUpClass(cls):
        subprocess.run([sys.executable, str(Path(__file__).with_name("import_programs.py")), "--root", str(ROOT)],
                       check=True, capture_output=True)
        cls.programs = {p["id"]: p for p in json.loads((GEN / "programs.json").read_text())["programs"]}

    def slots(self, pid):
        return [s for w in self.programs[pid]["weeks"] for wo in w["workouts"] for s in wo["slots"]]

    def test_shapes(self):
        expect = {"rw-full-body-3day-8wk": (8, {3}), "rw-upper-lower-4day-8wk": (8, {4}),
                  "rw-body-part-split-5day-8wk": (8, {5}), "rw-12-week": (12, {5, 6}),
                  "rw-intermediate-18wk": (18, {5}), "ss-strength-foundations": (12, {3})}
        for pid, (weeks, per) in expect.items():
            p = self.programs[pid]
            self.assertEqual(len(p["weeks"]), weeks, pid)
            self.assertEqual([w["number"] for w in p["weeks"]], list(range(1, weeks + 1)), pid)
            self.assertEqual({len(w["workouts"]) for w in p["weeks"]}, per, pid)

    def test_no_date_values_survive(self):
        for pid in self.programs:
            for s in self.slots(pid):
                self.assertNotRegex(s["reps"]["raw"], r"^\d{4}-\d{2}-\d{2}$", (pid, s["source"]))

    def test_twelve_week_repairs(self):
        repaired = [s for s in self.slots("rw-12-week") if "repairedFrom" in s["reps"]]
        self.assertEqual(len(repaired), 141)
        self.assertEqual({s["reps"]["raw"] for s in repaired}, {"4-6", "6-8", "8-10", "10-12", "12-15"})

    def test_sample_1rms_never_used(self):
        text = (GEN / "programs.json").read_text()
        for sample_load in ('"100-105"', '"72.5-77.5"', '"107.5"'):
            self.assertNotIn(sample_load, text)

    def test_twelve_week_week9_and_deload(self):
        weeks = self.programs["rw-12-week"]["weeks"]
        self.assertTrue(weeks[7]["isDeload"])
        self.assertEqual(weeks[8]["workouts"][0]["name"], "Full Body 1")

    def test_upper_lower_positional_names(self):
        for w in self.programs["rw-upper-lower-4day-8wk"]["weeks"]:
            self.assertEqual([wo["name"] for wo in w["workouts"]],
                             ["Lower Body #1", "Upper Body #1", "Lower Body #2", "Upper Body #2"])
            self.assertTrue(all(len(wo["slots"]) == 7 for wo in w["workouts"]))

    def test_supersets_rest_after_last_member(self):
        for pid in ("rw-12-week", "rw-intermediate-18wk"):
            for w in self.programs[pid]["weeks"]:
                for wo in w["workouts"]:
                    groups = {}
                    for s in wo["slots"]:
                        if "superset" in s:
                            groups.setdefault(s["superset"]["group"], []).append(s)
                    for members in groups.values():
                        for m in members[:-1]:
                            self.assertEqual(m["rest"]["maxSec"], 0, (pid, m["source"]))

    def test_retired_beginner_programs_are_not_bundled(self):
        # Beginner Options A-D were retired in Dec 2026; saved plans on them move to a current program in the app.
        self.assertFalse([pid for pid in self.programs if pid.startswith("beginner-")])
        # Their workbook still supplies coaching cues to the library.
        lib = {e["id"]: e for e in json.loads((GEN / "exercise_library.json").read_text())["exercises"]}
        self.assertIn("goblet_squat", lib)

    def test_no_video_urls_invented(self):
        lib = json.loads((GEN / "exercise_library.json").read_text())["exercises"]
        self.assertTrue(all(e["videoSources"] == [] for e in lib))

    def test_deterministic(self):
        before = (GEN / "programs.json").read_bytes()
        subprocess.run([sys.executable, str(Path(__file__).with_name("import_programs.py")), "--root", str(ROOT)],
                       check=True, capture_output=True)
        self.assertEqual(before, (GEN / "programs.json").read_bytes())


class GuidePrograms(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        GeneratedOutput.setUpClass.__func__(cls)

    def test_core_programs_with_12_weeks(self):
        ids = ["ss-strength-foundations", "ss-build-and-grow", "ss-lower-body-focus", "ss-muscle-builder-pro", "ss-strong-for-life", "ss-full-body-hypertrophy-2day"]
        days = [3, 4, 4, 5, 3, 2]
        for pid, d in zip(ids, days):
            p = self.programs[pid]
            self.assertEqual(len(p["weeks"]), 12)
            self.assertEqual({len(w["workouts"]) for w in p["weeks"]}, {d})

    def test_right_shoulder_plan(self):
        p = self.programs["ss-right-shoulder-3wk"]
        self.assertEqual((p["durationWeeks"], len(p["weeks"]), p["defaultDaysPerWeek"]), (3, 3, 4))
        self.assertEqual({len(w["workouts"]) for w in p["weeks"]}, {4})
        slots = p["weeks"][0]["workouts"][0]["slots"]
        self.assertEqual([(s["exerciseId"], s["sets"]["count"], s["reps"]["raw"]) for s in slots], [
            ("arm_circles", 2, "30 sec each side"), ("open_book", 2, "8 each side"), ("band_pull_apart", 2, "15"),
            ("wall_slide", 3, "10"), ("overhead_shrug", 3, "12"), ("db_row", 3, "10 each side"),
            ("prone_y_raise", 3, "10"), ("side_lying_external_rotation", 3, "12 each side"), ("face_pull", 3, "15"),
            ("push_up_plus", 3, "10"), ("dead_bug", 3, "8 each side"), ("cross_body_stretch", 3, "30 sec"),
            ("sleeper_stretch", 3, "30 sec"), ("doorway_stretch", 3, "30 sec"), ("lat_stretch", 3, "30 sec each side")])
        self.assertIn("right arm only", slots[4]["notes"])
        self.assertEqual([s["notes"] for s in slots[11:13]], ["Right side only.", "Right side only."])
        # Same weekly plan and progression rule as the other Steady Strength programmes (weeks 1-3 of the guide).
        grow = self.programs["ss-build-and-grow"]
        self.assertEqual(p["progression"], grow["progression"])
        for w, g in zip(p["weeks"], grow["weeks"]):
            self.assertEqual((w["phase"], w["phaseNote"], w["lowFatigueOptional"]),
                             (g["phase"], g["phaseNote"], g["lowFatigueOptional"]))
            self.assertEqual({s["effort"]["raw"] for wo in w["workouts"] for s in wo["slots"]},
                             {g["workouts"][0]["slots"][0]["effort"]["raw"]})
        self.assertEqual([w["workouts"][0]["slots"][0]["effort"]["raw"] for w in p["weeks"]], ["3", "1-2", "1-2"])
        # Every session is the same, every week.
        for w in p["weeks"]:
            for wo in w["workouts"]:
                self.assertEqual([(s["exerciseId"], s["sets"]["count"], s["reps"]["raw"]) for s in wo["slots"]],
                                 [(s["exerciseId"], s["sets"]["count"], s["reps"]["raw"]) for s in slots])

    def test_stronger_leaner_plan(self):
        p = self.programs["ss-stronger-leaner-12wk"]
        self.assertEqual((p["durationWeeks"], len(p["weeks"]), p["defaultDaysPerWeek"]), (12, 12, 3))
        self.assertEqual({len(w["workouts"]) for w in p["weeks"]}, {3})
        lib = {e["id"]: e for e in json.loads((GEN / "exercise_library.json").read_text())["exercises"]}
        hotel = set(next(x for x in json.loads((GEN / "equipment.json").read_text())["profiles"] if x["id"] == "hotel_gym")["equipment"])
        hotel |= {"bodyweight", "mat", "towel"}
        fits = lambda eid: all(any(o in hotel for o in req.split("/")) for req in lib[eid]["equipment"])
        first = p["weeks"][0]["workouts"]
        for wo in first:
            # About an hour a session, as asked.
            self.assertLessEqual(wo["estimatedMinutes"], 62, wo["name"])
            for s in wo["slots"]:
                # Every exercise works in a hotel gym as written or through its own first swap that fits.
                self.assertTrue(fits(s["exerciseId"]) or any(fits(a) for a in s["alternativeIds"]), s["exercise"])
            # Every session ends with light right-shoulder work at shorter rest, the same every week.
            shoulder = [s for s in wo["slots"] if (s["notes"] or "").startswith("Shoulder block")]
            self.assertTrue(shoulder, wo["name"])
            for s in shoulder:
                self.assertEqual((s["effort"]["raw"], s["rest"]["raw"]), ("3-4", "45-60sec"))
        # Same sessions every week; the shared weekly plan sets the effort of everything else; weeks 4 and 8 lighter.
        grow = self.programs["ss-build-and-grow"]
        for w, g in zip(p["weeks"], grow["weeks"]):
            self.assertEqual([[s["exerciseId"] for s in wo["slots"]] for wo in w["workouts"]],
                             [[s["exerciseId"] for s in wo["slots"]] for wo in first])
            self.assertEqual((w["phase"], w["lowFatigueOptional"], w["isDeload"]), (g["phase"], g["lowFatigueOptional"], False))
            self.assertEqual(w["workouts"][0]["slots"][0]["effort"]["raw"], g["workouts"][0]["slots"][0]["effort"]["raw"])
        self.assertEqual(p["progression"], grow["progression"])
        # Balanced week: chest and back each get 9 hard sets, side delts 5.
        sets = lambda pattern_ids: sum(s["sets"]["count"] for wo in first for s in wo["slots"] if lib[s["exerciseId"]]["pattern"] in pattern_ids)
        self.assertEqual(sets({"horizontal_push", "incline_push"}), 9)
        self.assertEqual(sets({"horizontal_pull", "vertical_pull"}), 9)
        self.assertEqual(sets({"lateral_raise"}), 5)

    def test_week_modifiers_change_effort_not_exercises(self):
        p = self.programs["ss-build-and-grow"]
        first = [s["exerciseId"] for s in p["weeks"][0]["workouts"][0]["slots"]]
        for w in p["weeks"]:
            self.assertEqual([s["exerciseId"] for s in w["workouts"][0]["slots"]], first)
        self.assertEqual(p["weeks"][0]["workouts"][0]["slots"][0]["effort"]["raw"], "3")
        self.assertEqual(p["weeks"][5]["workouts"][0]["slots"][0]["effort"]["raw"], "1-2")
        self.assertEqual([w["number"] for w in p["weeks"] if w["lowFatigueOptional"]], [4, 8])

    def test_guide_values(self):
        upper_a = self.programs["ss-build-and-grow"]["weeks"][0]["workouts"][0]["slots"]
        self.assertEqual([(s["exerciseId"], s["sets"]["count"], s["reps"]["raw"]) for s in upper_a][:2],
                         [("bench_press", 3, "6-10"), ("chest_supported_row", 3, "8-12")])
        life_c = self.programs["ss-strong-for-life"]["weeks"][0]["workouts"][2]
        self.assertTrue(life_c["optional"])
        self.assertEqual(life_c["slots"][0]["reps"]["perSide"], True)

    def test_main_lifts_are_library_main_lifts(self):
        import library_catalogue
        tiers = {e["id"]: e["tier"] for e in library_catalogue.parse()}
        for pid, p in self.programs.items():
            if p.get("family") != "steady-strength":
                continue
            for w in p["weeks"]:
                for wo in w["workouts"]:
                    for s in wo["slots"]:
                        self.assertEqual(s["isMainLift"], tiers[s["exerciseId"]] == "main", (pid, s["exercise"]))

    def test_guide_substitutions_first(self):
        import substitution
        self.assertEqual(substitution.CURATED["hip_thrust"][:2], ["machine_hip_thrust", "db_glute_bridge"])
        self.assertEqual(substitution.CURATED["leg_press"][:2], ["hack_squat", "goblet_squat"])


class ChangeRequestV5(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        GeneratedOutput.setUpClass.__func__(cls)
        cls.lib = json.loads((GEN / "exercise_library.json").read_text())["exercises"]

    def test_renames_keep_master_names_as_aliases(self):
        p = self.programs
        self.assertEqual(p["ss-lower-body-focus"]["name"], "Lower Emphasis")
        self.assertEqual(p["ss-lower-body-focus"]["masterName"], "Lower Body Focus")
        self.assertEqual(p["ss-muscle-builder-pro"]["name"], "Muscle Builder")
        self.assertEqual(p["ss-muscle-builder-pro"]["masterName"], "Muscle Builder Pro")

    def test_names_validator(self):
        import catalogue_meta
        self.assertEqual(catalogue_meta.names_errors(list(self.programs.values()), self.lib), [])
        dup = [dict(self.lib[0]), dict(self.lib[0])]
        self.assertTrue(catalogue_meta.names_errors([], dup))

    def test_catalogues_and_review_flags(self):
        import catalogue_meta
        cats = {pid: p["catalogue"] for pid, p in self.programs.items()}
        self.assertEqual(sorted(k for k, v in cats.items() if v == "core"),
                         ["ss-build-and-grow", "ss-full-body-hypertrophy-2day", "ss-lower-body-focus", "ss-muscle-builder-pro", "ss-right-shoulder-3wk", "ss-strength-foundations", "ss-strong-for-life", "ss-stronger-leaner-12wk"])
        self.assertEqual(len([v for v in cats.values() if v == "legacy"]), 0)
        for pid, p in self.programs.items():
            if pid in catalogue_meta.DRAFT_CORE:
                # Written for the owner and not reviewed yet: shown only while unreviewed content is shown.
                self.assertEqual((p["contentStatus"], p["reviewed"]), ("draft", None), pid)
            elif cats[pid] == "core":
                self.assertEqual((p["contentStatus"], p["reviewed"]), ("reviewed", True), pid)

    def test_template_display_names_are_unique(self):
        names = [wo["displayName"] for p in self.programs.values() for wo in p["weeks"][0]["workouts"]]
        self.assertEqual(len(names), len(set(n.lower() for n in names)))

    def test_no_video_is_approved_and_flags_present(self):
        self.assertTrue(all(e["video"]["status"] == "none_approved" and e["videoSources"] == [] for e in self.lib))
        by = {e["id"]: e for e in self.lib}
        for eid in ("nordic_curl", "trap_bar_deadlift", "front_squat"):
            self.assertTrue(by[eid]["contraindicationReviewFlag"], eid)
            self.assertTrue(by[eid]["easierRegression"], eid)
        self.assertNotIn("contraindicationReviewFlag", by["goblet_squat"])

    def test_ambiguous_defaults_follow_the_audit(self):
        grow = self.programs["ss-build-and-grow"]["weeks"][0]["workouts"]
        calf = lambda wo: next(s for s in wo["slots"] if "calf" in s["exerciseId"])
        self.assertEqual(calf(grow[1])["exerciseId"], "standing_calf_raise")      # Lower A: standing
        self.assertEqual(calf(grow[3])["exerciseId"], "seated_calf_raise")        # Lower B: seated
        self.assertTrue(calf(grow[1])["needsCoachConfirmation"])
        mb = self.programs["ss-muscle-builder-pro"]["weeks"][0]["workouts"]
        self.assertEqual(next(s for s in mb[2]["slots"] if "calf" in s["exerciseId"])["exerciseId"], "standing_calf_raise")   # Legs
        self.assertEqual(next(s for s in mb[4]["slots"] if "calf" in s["exerciseId"])["exerciseId"], "seated_calf_raise")     # Lower
        life_a = self.programs["ss-strong-for-life"]["weeks"][0]["workouts"][0]["slots"]
        self.assertEqual(next(s for s in life_a if "Seated" in s["exercise"])["exerciseId"], "seated_cable_row")
        mb_pull = self.programs["ss-muscle-builder-pro"]["weeks"][0]["workouts"][1]["slots"][0]
        self.assertEqual(mb_pull["exerciseId"], "assisted_pull_up")
        self.assertIn("pull_up", mb_pull["alternativeIds"])

    def test_report_states_what_is_blocked(self):
        text = (GEN / "IMPORT_REPORT.md").read_text()
        for phrase in ("Change request v5: status", "Specialisation modules", "Blocked", "needsCoachConfirmation"):
            self.assertIn(phrase, text)


class LibraryAndSwaps(unittest.TestCase):
    """Exercise library, equipment adaptation and coach decisions."""

    @classmethod
    def setUpClass(cls):
        GeneratedOutput.setUpClass.__func__(cls)
        cls.lib = {e["id"]: e for e in json.loads((GEN / "exercise_library.json").read_text())["exercises"]}
        import equipment
        cls.profiles = {p["id"]: p["equipment"] for p in equipment.PROFILES}

    def all_slots(self):
        return [(p, s) for p in self.programs.values() for w in p["weeks"] for wo in w["workouts"] for s in wo["slots"]]

    def test_every_slot_resolves_to_library(self):
        for p, s in self.all_slots():
            self.assertIn(s["exerciseId"], self.lib, (p["id"], s["exercise"]))

    def test_every_slot_has_an_option_in_every_profile(self):
        import substitution
        for p, s in self.all_slots():
            for prof, kit in self.profiles.items():
                choice, why = substitution.choose(s["exerciseId"], self.lib, kit,
                                                  max_difficulty=p.get("maxSwapDifficulty", 3),
                                                  slot_alternatives=s.get("alternativeIds", []))
                self.assertIsNotNone(choice, (p["id"], s["exercise"], prof, why))

    def test_beginner_swaps_stay_beginner_friendly(self):
        import substitution
        for p, s in self.all_slots():
            if p.get("maxSwapDifficulty") != 2:   # beginner-level programs
                continue
            for kit in self.profiles.values():
                choice, _ = substitution.choose(s["exerciseId"], self.lib, kit, max_difficulty=2)
                if choice != s["exerciseId"]:
                    self.assertLessEqual(self.lib[choice]["difficulty"], 2)

    def test_curated_order_wins(self):
        import substitution
        self.assertEqual(substitution.choose("trap_bar_deadlift", self.lib, self.profiles["basic_gym"])[0], "deadlift")
        self.assertEqual(substitution.choose("back_squat", self.lib, self.profiles["hotel_gym"])[0], "goblet_squat")
        self.assertEqual(substitution.choose("bench_press", self.lib, self.profiles["travel"])[0], "push_up")
        self.assertEqual(substitution.choose("goblet_squat", self.lib, self.profiles["full_gym"])[0], "goblet_squat")

    def test_dumbbell_fly_is_a_manual_chest_growth_alternative(self):
        import substitution
        options = substitution.options("db_bench_press", self.lib, self.profiles["home_dumbbells"], limit=12)
        self.assertIn("db_fly", options)

    def test_unavailable_exercise_can_be_excluded(self):
        import substitution
        choice, why = substitution.choose("leg_press", self.lib, self.profiles["full_gym"], exclude={"leg_press"})
        self.assertEqual((choice, why), ("hack_squat", "coach swap"))  # guide section 5: leg press -> hack squat

    def test_box_jumps_need_a_real_box(self):
        import substitution
        self.assertEqual(substitution.choose("box_jump", self.lib, self.profiles["travel"])[0], "squat_jump")

    def test_adapt_drops_percent_and_handles_sides_and_bodyweight(self):
        import substitution
        slot = {"pct1RM": {"min": 0.8, "max": 0.8, "lift": "squat"}, "effort": {"type": "rpe", "raw": "8"},
                "reps": {"kind": "fixed", "reps": 5, "raw": "5"}}
        a = substitution.adapt(slot, self.lib["back_squat"], self.lib["bulgarian_split_squat"])
        self.assertIsNone(a["pct1RM"])
        self.assertTrue(a["perSide"])
        a = substitution.adapt(slot, self.lib["back_squat"], self.lib["bodyweight_squat"])
        self.assertEqual((a["reps"]["min"], a["reps"]["max"]), (8, 15))
        a = substitution.adapt(slot, self.lib["back_squat"], self.lib["pin_squat"])
        self.assertNotIn("pct1RM", a)  # same 1RM lift: %1RM still valid

    def test_decisions_applied(self):
        s18 = [s for w in self.programs["rw-intermediate-18wk"]["weeks"] for wo in w["workouts"] for s in wo["slots"]]
        self.assertEqual(sum(1 for s in s18 if "correctedFrom" in (s["effort"] or {})), 15)
        self.assertTrue(all((s["effort"] or {}).get("max", 0) <= 4 for s in s18))
        self.assertTrue(all(s["sets"]["count"] for s in s18))
        self.assertTrue(all(s["rest"] is not None for s in s18))
        twelve = {s["source"]["row"]: s for w in self.programs["rw-12-week"]["weeks"] for wo in w["workouts"] for s in wo["slots"]}
        for calf, shrug in ((48, 49), (124, 125), (200, 201)):
            self.assertEqual(twelve[calf]["superset"]["group"], twelve[shrug]["superset"]["group"])
            self.assertEqual(twelve[calf]["rest"]["maxSec"], 0)
            self.assertGreater(twelve[shrug]["rest"]["maxSec"], 0)

    def test_main_lift_rule(self):
        fb = self.programs["rw-full-body-3day-8wk"]["weeks"][0]["workouts"][0]["slots"]
        self.assertTrue(fb[0]["isMainLift"])        # back squat, 3 min
        self.assertFalse(fb[-1]["isMainLift"])      # calf raise, 1 min

    def test_demo_search_and_tips(self):
        self.assertIn("Jeff Nippard", self.lib["back_squat"]["demoSearchQuery"])
        self.assertIn("advancedTip", self.lib["lateral_raise"])
        self.assertNotIn("advancedTip", self.lib["back_squat"])
        self.assertNotIn("advancedTip", self.lib["plank"])

    def test_every_library_entry_is_complete(self):
        for e in self.lib.values():
            self.assertTrue(e["cues"] and e["primaryMuscles"] and e["pattern"], e["id"])
            self.assertEqual(e["videoSources"], [])


class SessionVersions(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        LibraryAndSwaps.setUpClass.__func__(cls)
        import versions
        cls.v = versions
        cls.fb_a = cls.programs["ss-strength-foundations"]["weeks"][4]["workouts"][0]   # week 5, Full Body A
        cls.long = max((wo for w in cls.programs["rw-12-week"]["weeks"] for wo in w["workouts"]),
                       key=lambda wo: wo["estimatedMinutes"])

    def test_standard_is_unchanged(self):
        self.assertEqual(self.v.version(self.fb_a, "standard", self.lib)["slots"], self.fb_a["slots"])

    def test_low_energy_caps_sets_and_eases_effort(self):
        low = self.v.version(self.fb_a, "low_energy", self.lib)
        self.assertEqual(len(low["slots"]), len(self.fb_a["slots"]))
        self.assertTrue(all(s["sets"]["count"] <= 2 for s in low["slots"]))
        # Reps in reserve go up by one (easier).
        self.assertEqual(low["slots"][0]["effort"]["max"], self.fb_a["slots"][0]["effort"]["max"] + 1)

    def test_express_is_main_lifts_at_two_sets(self):
        ex = self.v.version(self.fb_a, "express", self.lib)
        self.assertTrue(ex["slots"] and all(s["isMainLift"] and s["sets"]["count"] <= 2 for s in ex["slots"]))
        self.assertLessEqual(self.v.estimate_minutes(ex, 0), 35)

    def test_minimum_is_two_mains_plus_core(self):
        m = self.v.version(self.fb_a, "minimum", self.lib)
        self.assertEqual(len(m["slots"]), 3)
        self.assertEqual(self.lib[m["slots"][-1]["exerciseId"]]["pattern"][:4], "core")
        self.assertLessEqual(self.v.estimate_minutes(m, 0), 25)

    def test_versions_never_modify_the_program(self):
        before = json.dumps(self.fb_a, sort_keys=True)
        for kind in ("low_energy", "express", "minimum"):
            self.v.version(self.fb_a, kind, self.lib)
        self.v.trim_options(self.long, self.lib)
        self.assertEqual(before, json.dumps(self.fb_a, sort_keys=True))

    def test_trim_offers_a_shorter_session(self):
        opts = self.v.trim_options(self.long, self.lib)
        self.assertTrue(opts)
        self.assertTrue(all(o["minutes"] < self.long["estimatedMinutes"] for o in opts))
        drop = next(o for o in opts if o["kind"] == "drop")
        self.assertTrue(all(s.get("isMainLift") or s in drop["workout"]["slots"] for s in drop["workout"]["slots"]))
        self.assertEqual(self.v.trim_options(self.fb_a, self.lib), [])  # already under 60


if __name__ == "__main__":
    unittest.main()


class EmilyWorkout(unittest.TestCase):
    """Emily's workout comes from the owner's workbook; every number below is a cell in that file."""

    @classmethod
    def setUpClass(cls):
        GeneratedOutput.setUpClass.__func__(cls)
        cls.p = cls.programs["emily-workout"]

    def test_shape(self):
        self.assertEqual(self.p["name"], "Emily's workout")
        self.assertEqual(len(self.p["weeks"]), 12)
        for w in self.p["weeks"]:
            self.assertEqual([len(wo["slots"]) for wo in w["workouts"]], [5, 5, 6])
        self.assertEqual([wo["name"] for wo in self.p["weeks"][0]["workouts"]],
                         ["Workout A (Monday)", "Workout B (Thursday)", "Workout C (Saturday)"])
        self.assertNotEqual(self.p["contentStatus"], "draft")
        self.assertEqual(self.p["catalogue"], "personal")

    def test_sets_reps_and_effort_follow_the_weeks(self):
        def slot(week, workout, i):
            return self.p["weeks"][week - 1]["workouts"][workout]["slots"][i]
        self.assertEqual((slot(1, 0, 0)["sets"]["count"], slot(1, 0, 0)["reps"]["raw"], slot(1, 0, 0)["effort"]["raw"]), (1, "10-15", "3-4"))
        self.assertEqual((slot(4, 0, 0)["sets"]["count"], slot(4, 0, 0)["reps"]["raw"], slot(4, 0, 0)["effort"]["raw"]), (3, "8-12", "2-3"))
        self.assertEqual((slot(4, 0, 3)["sets"]["count"], slot(4, 0, 3)["reps"]["raw"]), (2, "8-12"))
        self.assertEqual((slot(10, 0, 0)["sets"]["count"], slot(10, 0, 0)["reps"]["raw"], slot(10, 0, 0)["effort"]["raw"]), (3, "6-10", "1-3"))
        self.assertEqual(slot(10, 0, 3)["reps"]["raw"], "10-15")
        self.assertEqual((slot(12, 0, 0)["sets"]["count"], slot(12, 0, 0)["effort"]["raw"]), (2, "3-4"))
        self.assertEqual(slot(12, 0, 3)["sets"]["count"], 1)

    def test_per_leg_reps_and_phases(self):
        step_up = self.p["weeks"][0]["workouts"][1]["slots"][3]
        self.assertEqual(step_up["reps"]["raw"], "10-15 each side")
        self.assertEqual([w["phase"] for w in self.p["weeks"]],
                         ["Foundation"] * 3 + ["Build"] * 3 + ["Progress"] * 3 + ["Strength"] * 2 + ["Recovery"])
        self.assertTrue(self.p["weeks"][11]["isDeload"])

    def test_every_exercise_and_alternative_is_in_the_library(self):
        ids = {e["id"] for e in json.loads((GEN / "exercise_library.json").read_text())["exercises"]}
        for w in self.p["weeks"]:
            for wo in w["workouts"]:
                for s in wo["slots"]:
                    self.assertIn(s["exerciseId"], ids)
                    for a in s["alternativeIds"]:
                        self.assertIn(a, ids)

    def test_unmatched_alternative_is_kept_as_a_note(self):
        row = self.p["weeks"][0]["workouts"][2]["slots"][4]
        self.assertEqual(row["exerciseId"], "triceps_pushdown")
        self.assertEqual(row["alternativeIds"], [])
        self.assertIn("Triceps Press Machine", row["notes"])
