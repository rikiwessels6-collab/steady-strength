import Foundation
@testable import SteadyCore

/// Sessions from the retired Beginner 12-Week Strength (Option B), kept here so the progression and
/// session-version tests check the same numbers they always have. The program no longer ships.
enum RetiredBeginnerFixture {
    /// Week 1, Full Body A, goblet squat: 2 x 10-12 at RPE 6.
    static let gobletSlot: ExerciseSlot = decode(#"""
{"exercise":"GOBLET SQUAT","exerciseKey":"goblet squat","label":"GOBLET SQUAT","sets":{"raw":"2","count":2,"perSide":false},"reps":{"raw":"10-12","perSide":false,"kind":"range","min":10,"max":12},"effort":{"type":"rpe","raw":"6","min":6,"max":6},"rest":{"raw":"2min","minSec":120,"maxSec":120},"notes":"Main lift. Dumbbell at chest, sit down between your hips, heels flat, chest tall.","source":{"sheet":"Option B","row":11},"order":1,"isMainLift":true,"mainLiftBasis":"'Main lift.' in Notes","exerciseId":"goblet_squat","alternativeIds":[]}
"""#)

    /// Week 5, Full Body A.
    static let week5FullBodyA: ProgramWorkout = decode(#"""
{
 "rawName": "Full Body A",
 "slots": [
  {
   "exercise": "GOBLET SQUAT",
   "exerciseKey": "goblet squat",
   "label": "GOBLET SQUAT",
   "sets": {
    "raw": "3",
    "count": 3,
    "perSide": false
   },
   "reps": {
    "raw": "10-12",
    "perSide": false,
    "kind": "range",
    "min": 10,
    "max": 12
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "2min",
    "minSec": 120,
    "maxSec": 120
   },
   "notes": "Main lift.",
   "source": {
    "sheet": "Option B",
    "row": 103
   },
   "order": 1,
   "isMainLift": true,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "goblet_squat",
   "alternativeIds": []
  },
  {
   "exercise": "DUMBBELL BENCH PRESS",
   "exerciseKey": "dumbbell bench press",
   "label": "DUMBBELL BENCH PRESS",
   "sets": {
    "raw": "3",
    "count": 3,
    "perSide": false
   },
   "reps": {
    "raw": "10-12",
    "perSide": false,
    "kind": "range",
    "min": 10,
    "max": 12
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "2min",
    "minSec": 120,
    "maxSec": 120
   },
   "notes": "Main lift.",
   "source": {
    "sheet": "Option B",
    "row": 104
   },
   "order": 2,
   "isMainLift": true,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "db_bench_press",
   "alternativeIds": []
  },
  {
   "exercise": "SEATED CABLE ROW",
   "exerciseKey": "seated cable row",
   "label": "SEATED CABLE ROW",
   "sets": {
    "raw": "3",
    "count": 3,
    "perSide": false
   },
   "reps": {
    "raw": "10-12",
    "perSide": false,
    "kind": "range",
    "min": 10,
    "max": 12
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "2min",
    "minSec": 120,
    "maxSec": 120
   },
   "notes": "Main lift.",
   "source": {
    "sheet": "Option B",
    "row": 105
   },
   "order": 3,
   "isMainLift": true,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "seated_cable_row",
   "alternativeIds": []
  },
  {
   "exercise": "DUMBBELL ROMANIAN DEADLIFT",
   "exerciseKey": "dumbbell romanian deadlift",
   "label": "DUMBBELL ROMANIAN DEADLIFT",
   "sets": {
    "raw": "3",
    "count": 3,
    "perSide": false
   },
   "reps": {
    "raw": "10-12",
    "perSide": false,
    "kind": "range",
    "min": 10,
    "max": 12
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "2min",
    "minSec": 120,
    "maxSec": 120
   },
   "notes": "Main lift.",
   "source": {
    "sheet": "Option B",
    "row": 106
   },
   "order": 4,
   "isMainLift": true,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "db_rdl",
   "alternativeIds": []
  },
  {
   "exercise": "LATERAL RAISE",
   "exerciseKey": "lateral raise",
   "label": "LATERAL RAISE",
   "sets": {
    "raw": "2",
    "count": 2,
    "perSide": false
   },
   "reps": {
    "raw": "12-15",
    "perSide": false,
    "kind": "range",
    "min": 12,
    "max": 15
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "60sec",
    "minSec": 60,
    "maxSec": 60
   },
   "notes": null,
   "source": {
    "sheet": "Option B",
    "row": 107
   },
   "order": 5,
   "isMainLift": false,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "lateral_raise",
   "alternativeIds": []
  },
  {
   "exercise": "DEAD BUG",
   "exerciseKey": "dead bug",
   "label": "DEAD BUG",
   "sets": {
    "raw": "2",
    "count": 2,
    "perSide": false
   },
   "reps": {
    "raw": "8 each side",
    "perSide": true,
    "kind": "fixed",
    "reps": 8
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "45sec",
    "minSec": 45,
    "maxSec": 45
   },
   "notes": null,
   "source": {
    "sheet": "Option B",
    "row": 108
   },
   "order": 6,
   "isMainLift": false,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "dead_bug",
   "alternativeIds": []
  },
  {
   "exercise": "FARMER'S CARRY",
   "exerciseKey": "farmer's carry",
   "label": "FARMER'S CARRY",
   "sets": {
    "raw": "2",
    "count": 2,
    "perSide": false
   },
   "reps": {
    "raw": "30 m",
    "perSide": false,
    "kind": "distance",
    "minM": 30,
    "maxM": 30
   },
   "effort": {
    "type": "rpe",
    "raw": "7",
    "min": 7,
    "max": 7
   },
   "rest": {
    "raw": "60sec",
    "minSec": 60,
    "maxSec": 60
   },
   "notes": null,
   "source": {
    "sheet": "Option B",
    "row": 109
   },
   "order": 7,
   "isMainLift": false,
   "mainLiftBasis": "'Main lift.' in Notes",
   "exerciseId": "farmers_carry",
   "alternativeIds": []
  }
 ],
 "position": 1,
 "name": "Full Body A",
 "displayName": "Beginner 12-Week Strength, Option B (3 days) · Full Body A",
 "estimatedMinutes": 60
}
"""#)

    private static func decode<T: Decodable>(_ json: String) -> T {
        try! JSONDecoder().decode(T.self, from: Data(json.utf8))
    }
}
