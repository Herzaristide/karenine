//! One activity in detail, for the « Santé » tab's activity page.
//!
//!   anna garmin activity <id>  → {"ok":true,"id":…,"name":…,"type":…,"start":…,
//!                                 "summary":{…},"series":{…},"zones":[…],"laps":[…]}
//!
//! `series`: the curves along the activity, as Garmin samples them for its
//! charts (at most a few hundred points), aligned on `time` (seconds since
//! the start) and `distance` (metres): `hr` (bpm), `speed` (m/s),
//! `elevation` (m), `cadence` (steps or turns a minute), `power` (W), and the
//! route, `lat` and `lon` (degrees), sampled on the same points so the map
//! can be coloured by pace. A curve the activity does not have (no power
//! meter, no GPS on a treadmill…) is left out; a point without a reading is
//! null.

use super::Account;
use serde_json::{json, Map, Value};

fn num(v: &Value, key: &str) -> Value {
    match v.get(key) {
        Some(x) if x.is_number() => x.clone(),
        _ => Value::Null,
    }
}

fn text(v: &Value, key: &str) -> String {
    v.get(key).and_then(Value::as_str).unwrap_or("").to_string()
}

/// Garmin's metric keys for each curve, the first one present wins.
const CURVES: [(&str, &[&str]); 9] = [
    ("time", &["sumDuration", "sumElapsedDuration", "sumMovingDuration"]),
    ("distance", &["sumDistance"]),
    ("hr", &["directHeartRate"]),
    ("speed", &["directSpeed", "directGradeAdjustedSpeed"]),
    ("elevation", &["directElevation"]),
    ("cadence", &["directRunCadence", "directDoubleCadence", "directBikeCadence", "directSwimCadence"]),
    ("power", &["directPower"]),
    ("lat", &["directLatitude"]),
    ("lon", &["directLongitude"]),
];

/// The `details` answer → `{curve: [values]}`.
pub fn series(details: &Value) -> Value {
    let mut index: Map<String, Value> = Map::new();
    for d in details["metricDescriptors"].as_array().into_iter().flatten() {
        if let (Some(k), Some(i)) = (d["key"].as_str(), d["metricsIndex"].as_u64()) {
            index.insert(k.to_string(), json!(i));
        }
    }
    let rows: Vec<&Vec<Value>> = details["activityDetailMetrics"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|r| r["metrics"].as_array())
        .collect();
    let mut out = Map::new();
    for (name, keys) in CURVES {
        let Some(i) = keys
            .iter()
            .find_map(|k| index.get(*k).and_then(Value::as_u64))
        else {
            continue;
        };
        let values: Vec<Value> = rows
            .iter()
            .map(|r| match r.get(i as usize) {
                Some(v) if v.is_number() => v.clone(),
                _ => Value::Null,
            })
            .collect();
        if values.iter().any(|v| !v.is_null()) {
            out.insert(name.into(), Value::Array(values));
        }
    }
    Value::Object(out)
}

pub fn summary(a: &Value) -> Value {
    let s = &a["summaryDTO"];
    let first = |keys: &[&str]| {
        keys.iter()
            .map(|k| num(s, k))
            .find(|v| !v.is_null())
            .unwrap_or(Value::Null)
    };
    json!({
        "distance": num(s, "distance"),
        "duration": num(s, "duration"),
        "moving": num(s, "movingDuration"),
        "elevationGain": num(s, "elevationGain"),
        "elevationLoss": num(s, "elevationLoss"),
        "hr": num(s, "averageHR"),
        "maxHr": num(s, "maxHR"),
        "speed": num(s, "averageSpeed"),
        "maxSpeed": num(s, "maxSpeed"),
        "calories": num(s, "calories"),
        "cadence": first(&["averageRunCadence", "averageRunningCadenceInStepsPerMinute", "averageBikeCadence"]),
        "power": num(s, "averagePower"),
        "aerobic": num(s, "trainingEffect"),
        "anaerobic": num(s, "anaerobicTrainingEffect"),
    })
}

pub fn zones(v: &Value) -> Value {
    Value::Array(
        v.as_array()
            .into_iter()
            .flatten()
            .map(|z| {
                json!({
                    "zone": num(z, "zoneNumber"),
                    "seconds": num(z, "secsInZone"),
                    "low": num(z, "zoneLowBoundary"),
                })
            })
            .collect(),
    )
}

pub fn laps(v: &Value) -> Value {
    Value::Array(
        v["lapDTOs"]
            .as_array()
            .into_iter()
            .flatten()
            .map(|l| {
                json!({
                    "distance": num(l, "distance"),
                    "duration": num(l, "duration"),
                    "speed": num(l, "averageSpeed"),
                    "hr": num(l, "averageHR"),
                    "elevation": num(l, "elevationGain"),
                })
            })
            .collect(),
    )
}

pub fn run(id: &str) -> Result<Value, String> {
    if id.is_empty() || !id.chars().all(|c| c.is_ascii_digit()) {
        return Err(format!("garmin : activité « {id} » inconnue"));
    }
    let mut account = Account::load()?;
    let a = account.get(&format!("/activity-service/activity/{id}"))?;
    if a.is_null() {
        return Err(format!("garmin : activité « {id} » introuvable"));
    }
    let details = account
        .get(&format!(
            "/activity-service/activity/{id}/details?maxChartSize=500&maxPolylineSize=0&maxHeatMapSize=0"
        ))
        .unwrap_or(Value::Null);
    let z = account
        .get(&format!("/activity-service/activity/{id}/hrTimeInZones"))
        .unwrap_or(Value::Null);
    let l = account
        .get(&format!("/activity-service/activity/{id}/splits"))
        .unwrap_or(Value::Null);
    Ok(json!({
        "ok": true,
        "id": id,
        "name": text(&a, "activityName"),
        "type": text(&a["activityTypeDTO"], "typeKey"),
        "start": text(&a["summaryDTO"], "startTimeLocal"),
        "location": text(&a, "locationName"),
        "summary": summary(&a),
        "series": series(&details),
        "zones": zones(&z),
        "laps": laps(&l),
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_curves_are_read_by_their_keys() {
        let d = json!({
            "metricDescriptors": [
                { "metricsIndex": 0, "key": "directHeartRate" },
                { "metricsIndex": 1, "key": "sumDuration" },
                { "metricsIndex": 2, "key": "directPower" },
                { "metricsIndex": 3, "key": "directSpeed" },
                { "metricsIndex": 4, "key": "directLatitude" },
                { "metricsIndex": 5, "key": "directLongitude" }
            ],
            "activityDetailMetrics": [
                { "metrics": [120.0, 0.0, null, 2.9, 48.11, -1.68] },
                { "metrics": [131.0, 5.0, null, null, 48.12, -1.67] },
                { "metrics": [null, 10.0, null, 3.1, null, null] }
            ]
        });
        let s = series(&d);
        assert_eq!(s["hr"], json!([120.0, 131.0, null]));
        assert_eq!(s["time"], json!([0.0, 5.0, 10.0]));
        assert_eq!(s["speed"], json!([2.9, null, 3.1]));
        assert_eq!(s["lat"], json!([48.11, 48.12, null]));
        assert_eq!(s["lon"], json!([-1.68, -1.67, null]));
        // A curve with no reading at all is left out.
        assert!(s.get("power").is_none());
        assert!(s.get("elevation").is_none());
        assert_eq!(series(&Value::Null), json!({}));
    }

    #[test]
    fn the_summary_and_laps() {
        let a = json!({ "summaryDTO": { "distance": 10234.0, "averageHR": 148.0,
                                        "averageRunningCadenceInStepsPerMinute": 172.0 } });
        let s = summary(&a);
        assert_eq!(s["distance"], 10234.0);
        assert_eq!(s["cadence"], 172.0);
        assert!(s["power"].is_null());
        let l = laps(&json!({ "lapDTOs": [{ "distance": 1000.0, "duration": 300.0 }] }));
        assert_eq!(l[0]["duration"], 300.0);
        assert!(run("12; rm").is_err());
    }
}
