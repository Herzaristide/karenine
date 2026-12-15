//! The watch in the Agenda: a « Garmin » calendar, read only, merged by
//! `anna agenda` (google/calendar.rs) into Google's.
//!
//! - the activities done, at their time: `uid` = `activity:<id>`, which the
//!   shell opens in the « Santé » tab (its curves) instead of editing it;
//! - what the Garmin calendar plans (workouts, training plan sessions, races,
//!   events), all day: `uid` = `planned:<id>`.

use super::Account;
use crate::google::calendar::{Calendar, Event, Stamp};
use serde_json::Value;

pub const CALENDAR: &str = "garmin";
/// Garmin Connect's blue.
const COLOR: &str = "#11a9ed";

fn text(v: &Value, key: &str) -> String {
    v.get(key).and_then(Value::as_str).unwrap_or("").to_string()
}

/// `2026-12-12 07:01:22` (Garmin's `startTimeGMT`) → an instant in UTC.
pub fn gmt(s: &str) -> Option<Stamp> {
    let (date, time) = s.trim().split_once(' ')?;
    let mut d = Stamp::day(date)?;
    let mut parts = time.split(':').map(|p| p.split('.').next().unwrap_or(p).parse::<u32>());
    let (h, m) = (parts.next()?.ok()?, parts.next()?.ok()?);
    let sec = parts.next().and_then(Result::ok).unwrap_or(0);
    if h > 23 || m > 59 || sec > 60 {
        return None;
    }
    d.time = Some(h * 3600 + m * 60 + sec);
    d.utc = true;
    Some(d)
}

/// `10,2 km · 52 min · 148 bpm`.
pub fn summary(a: &Value) -> String {
    let mut parts = Vec::new();
    if let Some(m) = a["distance"].as_f64().filter(|m| *m > 0.0) {
        parts.push(format!("{:.1} km", m / 1000.0).replace('.', ","));
    }
    if let Some(s) = a["duration"].as_f64().filter(|s| *s > 0.0) {
        let min = (s / 60.0).round() as u64;
        parts.push(if min >= 60 {
            format!("{} h {:02}", min / 60, min % 60)
        } else {
            format!("{min} min")
        });
    }
    if let Some(hr) = a["averageHR"].as_f64() {
        parts.push(format!("{} bpm", hr.round()));
    }
    parts.join(" · ")
}

pub fn activities(list: &[Value]) -> Vec<Event> {
    list.iter()
        .filter_map(|a| {
            let id = a["activityId"].as_u64()?;
            let start = gmt(&text(a, "startTimeGMT"))?;
            let secs = a["duration"].as_f64().unwrap_or(0.0).max(60.0).round() as i64;
            let name = text(a, "activityName");
            Some(Event {
                calendar: CALENDAR.into(),
                uid: format!("activity:{id}"),
                title: if name.is_empty() {
                    text(&a["activityType"], "typeKey")
                } else {
                    name
                },
                location: text(a, "locationName"),
                notes: summary(a),
                start: start.iso(),
                end: start.plus_seconds(secs).iso(),
                all_day: false,
                read_only: true,
            })
        })
        .collect()
}

/// What is planned, from the calendar's months, between two days (`to`
/// excluded).
pub fn planned(months: &[Value], from: &str, to: &str) -> Vec<Event> {
    let mut out: Vec<Event> = months
        .iter()
        .filter_map(|m| m["calendarItems"].as_array())
        .flatten()
        .filter(|i| text(i, "itemType") != "activity")
        .filter_map(|i| {
            let day = Stamp::day(&text(i, "date"))?;
            let iso = day.iso();
            if iso.as_str() < from || iso.as_str() >= to {
                return None;
            }
            let id = match &i["id"] {
                Value::Number(n) => n.to_string(),
                Value::String(s) => s.clone(),
                _ => format!("{}-{}", iso, text(i, "title")),
            };
            Some(Event {
                calendar: CALENDAR.into(),
                uid: format!("planned:{id}"),
                title: text(i, "title"),
                location: String::new(),
                notes: text(i, "itemType"),
                start: iso,
                end: day.plus_days(1).iso(),
                all_day: true,
                read_only: true,
            })
        })
        .collect();
    out.dedup_by(|a, b| a.uid == b.uid);
    out
}

/// The months a range of days touches.
fn months(from: &Stamp, to: &Stamp) -> Vec<(i64, u32)> {
    let mut out = Vec::new();
    let (mut y, mut m) = (from.y, from.m);
    while (y, m) <= (to.y, to.m) && out.len() < 24 {
        out.push((y, m));
        if m == 12 {
            y += 1;
            m = 1;
        } else {
            m += 1;
        }
    }
    out
}

/// The Garmin calendar and its events between two local days (`to`
/// excluded).
pub fn agenda(from: &Stamp, to: &Stamp) -> Result<(Calendar, Vec<Event>), String> {
    let mut account = Account::load()?;
    let last = to.plus_days(-1).iso();
    let list = account.get(&format!(
        "/activitylist-service/activities/search/activities?startDate={}&endDate={last}&start=0&limit=200",
        from.iso()
    ))?;
    let mut events = activities(list.as_array().map(Vec::as_slice).unwrap_or(&[]));

    let mut cal = Vec::new();
    for (y, m) in months(from, to) {
        // The month is counted from 0, as in JavaScript.
        cal.push(account.get(&format!("/calendar-service/year/{y}/month/{}", m - 1))?);
    }
    events.extend(planned(&cal, &from.iso(), &to.iso()));

    Ok((
        Calendar {
            id: CALENDAR.into(),
            name: "Garmin".into(),
            color: COLOR.into(),
            read_only: true,
        },
        events,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn an_activity_lands_at_its_time() {
        let e = activities(&[json!({
            "activityId": 1234567890u64, "activityName": "Rennes Course",
            "startTimeGMT": "2026-12-12 07:01:22", "duration": 3125.4,
            "distance": 10234.0, "averageHR": 148.2,
            "activityType": { "typeKey": "running" }
        })]);
        assert_eq!(e.len(), 1);
        assert_eq!(e[0].uid, "activity:1234567890");
        assert_eq!(e[0].start, "2026-12-12T07:01:22Z");
        assert_eq!(e[0].end, "2026-12-12T07:53:27Z");
        assert_eq!(e[0].notes, "10,2 km · 52 min · 148 bpm");
        assert!(e[0].read_only && !e[0].all_day);
        assert!(gmt("2026-12-12").is_none());
    }

    #[test]
    fn planned_workouts_are_all_day_and_in_range() {
        let m = json!({ "calendarItems": [
            { "id": 7, "itemType": "workout", "date": "2026-12-14", "title": "Fractionné" },
            { "id": 8, "itemType": "activity", "date": "2026-12-14", "title": "Fait" },
            { "id": 9, "itemType": "race", "date": "2027-01-20", "title": "Semi" }
        ]});
        let p = planned(&[m], "2026-12-01", "2027-01-01");
        assert_eq!(p.len(), 1);
        assert_eq!(p[0].uid, "planned:7");
        assert_eq!((p[0].start.as_str(), p[0].end.as_str()), ("2026-12-14", "2026-12-15"));
        assert!(p[0].all_day);
    }

    #[test]
    fn months_cross_the_year() {
        let (a, b) = (
            Stamp::day("2026-11-28").unwrap(),
            Stamp::day("2027-01-09").unwrap(),
        );
        assert_eq!(months(&a, &b), vec![(2026, 11), (2026, 12), (2027, 1)]);
    }
}
