//! The training, as the watch sees it, for the « Santé » tab: the training
//! status and loads, the weeks' volume, the activities and what is planned,
//! with the VO2 max and the steps.
//!
//!   anna garmin health <day>     → {"ok":true,"day":…,"today":{…},
//!                                   "training":{…},"vo2max":…,"vo2History":[…],
//!                                   "steps":[…],"weeks":[…],"activities":[…],
//!                                   "planned":[…],"errors":{…}}
//!   anna garmin health cached    → the last answer, without asking Garmin
//!
//! `<day>` is a local day (`2026-12-12`). Every section comes from its own
//! endpoint of the unofficial API, and any of them may fail or be empty
//! (a watch without a training status, a week without activity…): a
//! section that fails is null, with its reason in `errors`, and the others
//! still come. Only when the account itself is refused does the whole
//! answer fail.
//!
//! The figures are passed on as Garmin gives them, renamed and trimmed:
//! seconds, metres, metres a second, beats per minute.

use super::Account;
use crate::google::calendar::Stamp;
use serde_json::{json, Map, Value};
use std::path::PathBuf;

pub fn cache_path() -> PathBuf {
    PathBuf::from(crate::paths::runtime_dir()).join("anna-garmin-health.json")
}

/// A number from Garmin's JSON, or null.
fn num(v: &Value, key: &str) -> Value {
    match v.get(key) {
        Some(x) if x.is_number() => x.clone(),
        _ => Value::Null,
    }
}

fn text(v: &Value, key: &str) -> String {
    v.get(key).and_then(Value::as_str).unwrap_or("").to_string()
}

pub fn today(v: &Value) -> Value {
    if v.is_null() {
        return Value::Null;
    }
    json!({
        "steps": num(v, "totalSteps"),
        "stepGoal": num(v, "dailyStepGoal"),
        "distance": num(v, "totalDistanceMeters"),
    })
}

/// `PRODUCTIVE_3` → `productive`: Garmin numbers the variants of a phrase.
fn phrase(text: &str) -> String {
    text.trim_end_matches(|c: char| c.is_ascii_digit())
        .trim_end_matches('_')
        .to_lowercase()
}

/// The entry of the watch that counts (`primaryTrainingDevice`), else the
/// first: Garmin keys these maps by device id.
fn primary(map: &Value) -> Value {
    let Some(m) = map.as_object() else {
        return Value::Null;
    };
    m.values()
        .find(|d| d["primaryTrainingDevice"].as_bool() == Some(true))
        .or_else(|| m.values().next())
        .cloned()
        .unwrap_or(Value::Null)
}

/// The training status, its loads and the four weeks' load balance:
///
///   {status, acute, chronic, chronicMin, chronicMax, ratio, ratioStatus,
///    balance: {aerobicLow, aerobicHigh, anaerobic, feedback}}
///
/// `acute` is the load of the last 7 days, `chronic` that of the last 4
/// weeks, its sound range between `chronicMin` and `chronicMax`.
///
/// `balance`'s parts are `{value, min, max}` (the target between min and
/// max). Null when the watch gives no status at all.
pub fn training(v: &Value) -> Value {
    let s = primary(&v["mostRecentTrainingStatus"]["latestTrainingStatusData"]);
    let b = primary(&v["mostRecentTrainingLoadBalance"]["metricsTrainingLoadBalanceDTOMap"]);
    if s.is_null() && b.is_null() {
        return Value::Null;
    }
    let a = &s["acuteTrainingLoadDTO"];
    let part = |key: &str| {
        json!({
            "value": num(&b, &format!("monthlyLoad{key}")),
            "min": num(&b, &format!("monthlyLoad{key}TargetMin")),
            "max": num(&b, &format!("monthlyLoad{key}TargetMax")),
        })
    };
    json!({
        "status": phrase(&text(&s, "trainingStatusFeedbackPhrase")),
        "acute": num(a, "dailyTrainingLoadAcute"),
        "chronic": num(a, "dailyTrainingLoadChronic"),
        "chronicMin": num(a, "minTrainingLoadChronic"),
        "chronicMax": num(a, "maxTrainingLoadChronic"),
        "ratio": num(a, "dailyAcuteChronicWorkloadRatio"),
        "ratioStatus": text(a, "acwrStatus").to_lowercase(),
        "balance": if b.is_null() {
            Value::Null
        } else {
            json!({
                "aerobicLow": part("AerobicLow"),
                "aerobicHigh": part("AerobicHigh"),
                "anaerobic": part("Anaerobic"),
                "feedback": phrase(&text(&b, "trainingBalanceFeedbackPhrase")),
            })
        },
    })
}

/// The most recent VO2 max (running, else cycling) of the range.
pub fn vo2max(v: &Value) -> Value {
    let Some(list) = v.as_array() else {
        return Value::Null;
    };
    list.iter()
        .rev()
        .find_map(|d| {
            ["generic", "cycling"].iter().find_map(|k| {
                let x = &d[*k];
                [num(x, "vo2MaxPreciseValue"), num(x, "vo2MaxValue")]
                    .into_iter()
                    .find(|n| !n.is_null())
            })
        })
        .unwrap_or(Value::Null)
}

/// Every VO2 max of the range, oldest first: `[{day, value}]`.
pub fn vo2_history(v: &Value) -> Value {
    let Some(list) = v.as_array() else {
        return json!([]);
    };
    Value::Array(
        list.iter()
            .filter_map(|d| {
                let value = ["generic", "cycling"].iter().find_map(|k| {
                    let x = &d[*k];
                    [num(x, "vo2MaxPreciseValue"), num(x, "vo2MaxValue")]
                        .into_iter()
                        .find(|n| !n.is_null())
                })?;
                let day = ["generic", "cycling"]
                    .iter()
                    .map(|k| text(&d[*k], "calendarDate"))
                    .find(|s| !s.is_empty())
                    .unwrap_or_default();
                Some(json!({ "day": day, "value": value }))
            })
            .collect(),
    )
}

pub fn steps(v: &Value) -> Value {
    let Some(list) = v.as_array() else {
        return json!([]);
    };
    Value::Array(
        list.iter()
            .map(|d| {
                json!({
                    "day": text(d, "calendarDate"),
                    "steps": num(d, "totalSteps"),
                    "goal": num(d, "stepGoal"),
                })
            })
            .collect(),
    )
}

pub fn activities(v: &Value) -> Value {
    let Some(list) = v.as_array() else {
        return json!([]);
    };
    Value::Array(
        list.iter()
            .map(|a| {
                json!({
                    "id": num(a, "activityId"),
                    "name": text(a, "activityName"),
                    "type": text(&a["activityType"], "typeKey"),
                    // `2026-12-12 08:01:22`, local.
                    "start": text(a, "startTimeLocal"),
                    "distance": num(a, "distance"),
                    "duration": num(a, "duration"),
                    // m/s.
                    "speed": num(a, "averageSpeed"),
                    "hr": num(a, "averageHR"),
                    "elevation": num(a, "elevationGain"),
                    "load": num(a, "activityTrainingLoad"),
                    "aerobic": num(a, "aerobicTrainingEffect"),
                    "anaerobic": num(a, "anaerobicTrainingEffect"),
                    // `TEMPO`, `VO2MAX`… → `tempo`, `vo2max`.
                    "label": text(a, "trainingEffectLabel").to_lowercase(),
                })
            })
            .collect(),
    )
}

/// The Monday of `day`'s week.
fn monday(day: Stamp) -> Stamp {
    // 1970-01-01 was a Thursday.
    let days = day.epoch().div_euclid(86400);
    day.plus_days(-(days + 3).rem_euclid(7))
}

/// The totals of the `n` weeks up to `day`'s (Monday to Sunday), oldest
/// first: `[{start, count, distance, duration, load}]`, from the activities
/// as `activities` gives them.
pub fn weeks(acts: &Value, day: &str, n: i64) -> Value {
    let Some(d) = Stamp::day(day) else {
        return json!([]);
    };
    let first = monday(d).plus_days(-7 * (n - 1));
    let mut out: Vec<(u32, f64, f64, f64)> = vec![(0, 0.0, 0.0, 0.0); n as usize];
    for a in acts.as_array().into_iter().flatten() {
        let start = text(a, "start");
        let Some(s) = start.get(..10).and_then(Stamp::day) else {
            continue;
        };
        let i = (s.epoch() - first.epoch()).div_euclid(7 * 86400);
        if !(0..n).contains(&i) {
            continue;
        }
        let w = &mut out[i as usize];
        let f = |k: &str| a[k].as_f64().unwrap_or(0.0);
        w.0 += 1;
        w.1 += f("distance");
        w.2 += f("duration");
        w.3 += f("load");
    }
    Value::Array(
        out.iter()
            .enumerate()
            .map(|(i, w)| {
                json!({
                    "start": first.plus_days(7 * i as i64).iso(),
                    "count": w.0,
                    "distance": w.1.round(),
                    "duration": w.2.round(),
                    "load": w.3.round(),
                })
            })
            .collect(),
    )
}

/// What the Garmin calendar plans from `day` on: workouts, training plan
/// sessions, races, events — not the activities already done.
pub fn planned(months: &[Value], day: &str) -> Value {
    let mut items: Vec<Value> = months
        .iter()
        .filter_map(|m| m["calendarItems"].as_array())
        .flatten()
        .filter(|i| text(i, "itemType") != "activity" && text(i, "date").as_str() >= day)
        .map(|i| {
            json!({
                "day": text(i, "date"),
                "title": text(i, "title"),
                "kind": text(i, "itemType"),
            })
        })
        .collect();
    items.sort_by_key(|i| text(i, "day"));
    items.dedup();
    items.truncate(8);
    Value::Array(items)
}

fn month_path(s: &Stamp) -> String {
    // The month is counted from 0, as in JavaScript.
    format!("/calendar-service/year/{}/month/{}", s.y, s.m - 1)
}

/// The weeks of volume shown.
const WEEKS: i64 = 8;
/// The recent activities listed.
const RECENT: usize = 10;

fn fetch(day: &str) -> Result<Value, String> {
    let d = Stamp::day(day).ok_or_else(|| crate::i18n::tr("google.bad_dates"))?;
    let mut account = Account::load()?;
    let dn = crate::google::encode(&account.config.display_name);
    let fortnight = d.plus_days(-13).iso();
    let quarter = d.plus_days(-90).iso();
    let since = monday(d).plus_days(-7 * (WEEKS - 1)).iso();

    let mut errors = Map::new();
    let mut get = |name: &str, path: String| -> Value {
        match account.get(&path) {
            Ok(v) => v,
            Err(e) => {
                errors.insert(name.into(), Value::String(e));
                Value::Null
            }
        }
    };

    let summary = get(
        "today",
        format!("/usersummary-service/usersummary/daily/{dn}?calendarDate={day}"),
    );
    let training_v = get(
        "training",
        format!("/metrics-service/metrics/trainingstatus/aggregated/{day}"),
    );
    let vo2_v = get(
        "vo2max",
        format!("/metrics-service/metrics/maxmet/daily/{quarter}/{day}"),
    );
    let steps_v = get(
        "steps",
        format!("/usersummary-service/stats/steps/daily/{fortnight}/{day}"),
    );
    let acts_v = get(
        "activities",
        format!(
            "/activitylist-service/activities/search/activities?startDate={since}&endDate={day}&start=0&limit=200"
        ),
    );
    // This month, and the next (the 1st plus 32 days).
    let first = Stamp { d: 1, ..d };
    let cal = [
        get("planned", month_path(&first)),
        get("planned", month_path(&first.plus_days(32))),
    ];

    // Everything refused: the account, not a section.
    if errors.len() >= 6 {
        let first = errors.values().next().and_then(Value::as_str).unwrap_or("");
        return Err(first.to_string());
    }

    let acts = activities(&acts_v);
    let recent: Vec<Value> = acts
        .as_array()
        .map(|a| a.iter().take(RECENT).cloned().collect())
        .unwrap_or_default();
    Ok(json!({
        "ok": true,
        "day": day,
        "name": account.config.full_name,
        "today": today(&summary),
        "training": training(&training_v),
        "vo2max": vo2max(&vo2_v),
        "vo2History": vo2_history(&vo2_v),
        "steps": steps(&steps_v),
        "weeks": weeks(&acts, day, WEEKS),
        "activities": recent,
        "planned": planned(&cal, day),
        "errors": errors,
    }))
}

pub fn run(day: &str) -> Result<Value, String> {
    if day == "cached" {
        return std::fs::read_to_string(cache_path())
            .ok()
            .and_then(|t| serde_json::from_str(&t).ok())
            .ok_or_else(|| "garmin : rien en cache".to_string());
    }
    let v = fetch(day)?;
    let _ = std::fs::write(cache_path(), v.to_string());
    Ok(v)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_day_is_trimmed() {
        let t = today(&json!({
            "totalSteps": 8412, "dailyStepGoal": 7500, "restingHeartRate": 52
        }));
        assert_eq!(t["steps"], 8412);
        assert_eq!(t["stepGoal"], 7500);
        assert!(t.get("restingHr").is_none());
        assert!(today(&Value::Null).is_null());
    }

    #[test]
    fn the_latest_vo2max() {
        let v = vo2max(&json!([
            { "generic": { "vo2MaxPreciseValue": 48.2 } },
            { "generic": null, "cycling": { "vo2MaxValue": 50 } }
        ]));
        assert_eq!(v, 50);
    }

    #[test]
    fn the_training_status_of_the_primary_watch() {
        let t = training(&json!({
            "mostRecentTrainingStatus": { "latestTrainingStatusData": {
                "1": { "primaryTrainingDevice": false, "trainingStatusFeedbackPhrase": "DETRAINING_1" },
                "2": {
                    "primaryTrainingDevice": true, "trainingStatusFeedbackPhrase": "PRODUCTIVE_3",
                    "acuteTrainingLoadDTO": {
                        "dailyTrainingLoadAcute": 640, "dailyTrainingLoadChronic": 510,
                        "dailyAcuteChronicWorkloadRatio": 1.2, "acwrStatus": "OPTIMAL"
                    }
                }
            }},
            "mostRecentTrainingLoadBalance": { "metricsTrainingLoadBalanceDTOMap": {
                "2": {
                    "monthlyLoadAerobicLow": 700, "monthlyLoadAerobicLowTargetMin": 500,
                    "monthlyLoadAerobicLowTargetMax": 900, "monthlyLoadAnaerobic": 80,
                    "trainingBalanceFeedbackPhrase": "ANAEROBIC_SHORTAGE"
                }
            }}
        }));
        assert_eq!(t["status"], "productive");
        assert_eq!(t["acute"], 640);
        assert_eq!(t["ratioStatus"], "optimal");
        assert_eq!(
            t["balance"]["aerobicLow"],
            json!({ "value": 700, "min": 500, "max": 900 })
        );
        assert_eq!(t["balance"]["anaerobic"]["value"], 80);
        assert!(t["balance"]["anaerobic"]["min"].is_null());
        assert_eq!(t["balance"]["feedback"], "anaerobic_shortage");
        assert!(training(&json!({})).is_null());
    }

    #[test]
    fn the_weeks_add_up() {
        // 2026-12-21 is a Monday.
        assert_eq!(
            monday(Stamp::day("2026-12-27").unwrap()).iso(),
            "2026-12-21"
        );
        assert_eq!(
            monday(Stamp::day("2026-12-21").unwrap()).iso(),
            "2026-12-21"
        );
        let acts = json!([
            { "start": "2026-12-22 08:00:00", "distance": 10000.4, "duration": 3000, "load": 120 },
            { "start": "2026-12-21 18:00:00", "distance": 5000, "duration": 1500, "load": null },
            { "start": "2026-12-20 12:41:40", "distance": 10577, "duration": 3939, "load": 180 },
            { "start": "2026-11-01 12:00:00", "distance": 1, "duration": 1, "load": 1 }
        ]);
        let w = weeks(&acts, "2026-12-23", 2);
        assert_eq!(
            w,
            json!([
                { "start": "2026-12-14", "count": 1, "distance": 10577.0, "duration": 3939.0, "load": 180.0 },
                { "start": "2026-12-21", "count": 2, "distance": 15000.0, "duration": 4500.0, "load": 120.0 }
            ])
        );
    }

    #[test]
    fn the_vo2max_history() {
        let v = vo2_history(&json!([
            { "generic": { "calendarDate": "2026-11-01", "vo2MaxPreciseValue": 47.8 } },
            { "generic": null, "cycling": { "calendarDate": "2026-11-05", "vo2MaxValue": 50 } },
            { "generic": null }
        ]));
        assert_eq!(
            v,
            json!([{ "day": "2026-11-01", "value": 47.8 }, { "day": "2026-11-05", "value": 50 }])
        );
    }

    #[test]
    fn only_what_is_planned_from_today() {
        let m = json!({ "calendarItems": [
            { "itemType": "activity", "date": "2026-12-13", "title": "Course" },
            { "itemType": "workout", "date": "2026-12-11", "title": "Hier" },
            { "itemType": "workout", "date": "2026-12-14", "title": "Fractionné" },
            { "itemType": "race", "date": "2026-12-13", "title": "10 km" }
        ]});
        let p = planned(&[m], "2026-12-12");
        let titles: Vec<&str> = p
            .as_array()
            .unwrap()
            .iter()
            .map(|i| i["title"].as_str().unwrap())
            .collect();
        assert_eq!(titles, vec!["10 km", "Fractionné"]);
        assert_eq!(
            month_path(&Stamp::day("2026-12-12").unwrap()),
            "/calendar-service/year/2026/month/11"
        );
    }
}
