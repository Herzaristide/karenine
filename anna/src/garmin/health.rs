//! A day's figures from the watch, for the « Santé » tab.
//!
//!   anna garmin health <day>     → {"ok":true,"day":…,"today":{…},"sleep":{…},
//!                                   "hrv":{…},"readiness":{…},"vo2max":…,
//!                                   "steps":[…],"activities":[…],
//!                                   "planned":[…],"errors":{…}}
//!   anna garmin health cached    → the last answer, without asking Garmin
//!
//! `<day>` is a local day (`2026-12-12`). Every section comes from its own
//! endpoint of the unofficial API, and any of them may fail or be empty
//! (a watch that does not measure HRV, a night without sleep data…): a
//! section that fails is null, with its reason in `errors`, and the others
//! still come. Only when the account itself is refused does the whole
//! answer fail.
//!
//! The figures are passed on as Garmin gives them, renamed and trimmed:
//! seconds, metres, beats per minute, kilocalories.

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
        "calories": num(v, "totalKilocalories"),
        "activeCalories": num(v, "activeKilocalories"),
        "restingHr": num(v, "restingHeartRate"),
        "restingHr7": num(v, "lastSevenDaysAvgRestingHeartRate"),
        "minHr": num(v, "minHeartRate"),
        "maxHr": num(v, "maxHeartRate"),
        "stress": num(v, "averageStressLevel"),
        "bodyBattery": num(v, "bodyBatteryMostRecentValue"),
        "bodyBatteryHigh": num(v, "bodyBatteryHighestValue"),
        "bodyBatteryLow": num(v, "bodyBatteryLowestValue"),
        "intensityModerate": num(v, "moderateIntensityMinutes"),
        "intensityVigorous": num(v, "vigorousIntensityMinutes"),
        "intensityGoal": num(v, "intensityMinutesGoal"),
        "floors": num(v, "floorsAscended"),
        "spo2": num(v, "averageSpo2"),
    })
}

pub fn sleep(v: &Value) -> Value {
    let d = &v["dailySleepDTO"];
    if d.is_null() || d["sleepTimeSeconds"].is_null() {
        return Value::Null;
    }
    let score = &d["sleepScores"]["overall"];
    json!({
        "seconds": num(d, "sleepTimeSeconds"),
        "deep": num(d, "deepSleepSeconds"),
        "light": num(d, "lightSleepSeconds"),
        "rem": num(d, "remSleepSeconds"),
        "awake": num(d, "awakeSleepSeconds"),
        // Local times, in milliseconds since the epoch as if UTC.
        "start": num(d, "sleepStartTimestampLocal"),
        "end": num(d, "sleepEndTimestampLocal"),
        "score": num(score, "value"),
        "quality": text(score, "qualifierKey"),
        "hrv": num(v, "avgOvernightHrv"),
    })
}

pub fn hrv(v: &Value) -> Value {
    let s = &v["hrvSummary"];
    if s.is_null() {
        return Value::Null;
    }
    let b = &s["baseline"];
    json!({
        "lastNight": num(s, "lastNightAvg"),
        "weekly": num(s, "weeklyAvg"),
        "status": text(s, "status"),
        "low": num(b, "balancedLow"),
        "high": num(b, "balancedUpper"),
    })
}

/// The latest of the day's readiness scores (one per wake-up or activity).
pub fn readiness(v: &Value) -> Value {
    let list = match v {
        Value::Array(a) => a.clone(),
        Value::Object(_) => vec![v.clone()],
        _ => return Value::Null,
    };
    let Some(r) = list
        .iter()
        .filter(|r| r["score"].is_number())
        .max_by_key(|r| text(r, "timestampLocal"))
    else {
        return Value::Null;
    };
    json!({ "score": num(r, "score"), "level": text(r, "level") })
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

/// The day's heart rate, in `buckets` equal slices from its first to its
/// last reading (the mean of each, null where the watch was off):
/// `{start, end, values, min, max, resting}`, the times in milliseconds
/// since the epoch.
pub fn hr_day(v: &Value, buckets: usize) -> Value {
    let points: Vec<(f64, f64)> = v["heartRateValues"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|p| Some((p.get(0)?.as_f64()?, p.get(1)?.as_f64()?)))
                .collect()
        })
        .unwrap_or_default();
    if points.len() < 2 || buckets == 0 {
        return Value::Null;
    }
    let (start, end) = (points[0].0, points[points.len() - 1].0);
    let span = (end - start).max(1.0);
    let mut sum = vec![0.0; buckets];
    let mut count = vec![0u32; buckets];
    for (t, bpm) in &points {
        let i = (((t - start) / span) * buckets as f64) as usize;
        let i = i.min(buckets - 1);
        sum[i] += bpm;
        count[i] += 1;
    }
    let values: Vec<Value> = sum
        .iter()
        .zip(&count)
        .map(|(s, c)| {
            if *c == 0 {
                Value::Null
            } else {
                json!((s / *c as f64).round())
            }
        })
        .collect();
    json!({
        "start": start, "end": end, "values": values,
        "min": num(v, "minHeartRate"), "max": num(v, "maxHeartRate"),
        "resting": num(v, "restingHeartRate"),
    })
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
                    "hr": num(a, "averageHR"),
                    "calories": num(a, "calories"),
                    "elevation": num(a, "elevationGain"),
                    "effect": num(a, "aerobicTrainingEffect"),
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

fn fetch(day: &str) -> Result<Value, String> {
    let d = Stamp::day(day).ok_or_else(|| crate::i18n::tr("google.bad_dates"))?;
    let mut account = Account::load()?;
    let dn = crate::google::encode(&account.config.display_name);
    let week = d.plus_days(-13).iso();
    let quarter = d.plus_days(-90).iso();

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
    let sleep_v = get(
        "sleep",
        format!("/wellness-service/wellness/dailySleepData/{dn}?date={day}&nonSleepBufferMinutes=60"),
    );
    let hrv_v = get("hrv", format!("/hrv-service/hrv/{day}"));
    let ready_v = get(
        "readiness",
        format!("/metrics-service/metrics/trainingreadiness/{day}"),
    );
    let vo2_v = get(
        "vo2max",
        format!("/metrics-service/metrics/maxmet/daily/{quarter}/{day}"),
    );
    let hr_v = get(
        "heartRate",
        format!("/wellness-service/wellness/dailyHeartRate/{dn}?date={day}"),
    );
    let steps_v = get(
        "steps",
        format!("/usersummary-service/stats/steps/daily/{week}/{day}"),
    );
    let acts_v = get(
        "activities",
        "/activitylist-service/activities/search/activities?start=0&limit=8".into(),
    );
    // This month, and the next (the 1st plus 32 days).
    let first = Stamp { d: 1, ..d };
    let cal = [
        get("planned", month_path(&first)),
        get("planned", month_path(&first.plus_days(32))),
    ];

    // Everything refused: the account, not a section.
    if errors.len() >= 9 {
        let first = errors.values().next().and_then(Value::as_str).unwrap_or("");
        return Err(first.to_string());
    }

    Ok(json!({
        "ok": true,
        "day": day,
        "name": account.config.full_name,
        "today": today(&summary),
        "sleep": sleep(&sleep_v),
        "hrv": hrv(&hrv_v),
        "readiness": readiness(&ready_v),
        "vo2max": vo2max(&vo2_v),
        "vo2History": vo2_history(&vo2_v),
        "heartRate": hr_day(&hr_v, 144),
        "steps": steps(&steps_v),
        "activities": activities(&acts_v),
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
            "totalSteps": 8412, "dailyStepGoal": 7500, "restingHeartRate": 52,
            "bodyBatteryMostRecentValue": 64, "averageStressLevel": null
        }));
        assert_eq!(t["steps"], 8412);
        assert_eq!(t["restingHr"], 52);
        assert_eq!(t["bodyBattery"], 64);
        assert!(t["stress"].is_null());
        assert!(today(&Value::Null).is_null());
    }

    #[test]
    fn a_night_is_read() {
        let s = sleep(&json!({
            "dailySleepDTO": {
                "sleepTimeSeconds": 27000, "deepSleepSeconds": 5400,
                "sleepScores": { "overall": { "value": 82, "qualifierKey": "GOOD" } }
            },
            "avgOvernightHrv": 61.0
        }));
        assert_eq!(s["seconds"], 27000);
        assert_eq!(s["score"], 82);
        assert_eq!(s["quality"], "GOOD");
        assert_eq!(s["hrv"], 61.0);
        assert!(sleep(&json!({ "dailySleepDTO": { "sleepTimeSeconds": null } })).is_null());
    }

    #[test]
    fn the_latest_readiness_and_vo2max() {
        let r = readiness(&json!([
            { "score": 40, "level": "LOW", "timestampLocal": "2026-12-12T07:00:00.0" },
            { "score": 71, "level": "HIGH", "timestampLocal": "2026-12-12T09:30:00.0" }
        ]));
        assert_eq!(r["score"], 71);
        assert!(readiness(&json!([])).is_null());
        let v = vo2max(&json!([
            { "generic": { "vo2MaxPreciseValue": 48.2 } },
            { "generic": null, "cycling": { "vo2MaxValue": 50 } }
        ]));
        assert_eq!(v, 50);
    }

    #[test]
    fn the_days_heart_rate_is_bucketed() {
        let h = hr_day(
            &json!({ "restingHeartRate": 50, "heartRateValues": [
                [0, 60], [100, 70], [500, null], [900, 100], [1000, 110]
            ]}),
            4,
        );
        assert_eq!(h["start"], 0.0);
        assert_eq!(h["end"], 1000.0);
        assert_eq!(h["values"], json!([65.0, null, null, 105.0]));
        assert_eq!(h["resting"], 50);
        assert!(hr_day(&json!({ "heartRateValues": null }), 4).is_null());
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
