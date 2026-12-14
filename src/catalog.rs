use chrono::DateTime;
use md5::{Digest, Md5};
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    ffi::{c_char, CStr, CString},
};

#[derive(Deserialize)]
struct Manifest {
    versions: Vec<Entry>,
}
#[derive(Deserialize)]
struct Entry {
    #[serde(alias = "version")]
    id: String,
    #[serde(rename = "type")]
    kind: String,
    #[serde(rename = "releaseTime")]
    time: String,
}
#[derive(Serialize)]
struct Version {
    id: String,
    group: &'static str,
    released: i64,
}

fn category(id: &str, kind: &str) -> &'static str {
    match id {
        "15w14a"
        | "1.RV-Pre1"
        | "3D Shareware v1.34"
        | "20w14infinite"
        | "22w13oneblockatatime"
        | "23w13a_or_b"
        | "24w14potato"
        | "25w14craftmine"
        | "26w14a"
        | "2.0 Blue"
        | "2.0 Red"
        | "2.0 Purple" => "april",
        _ => match kind {
            "release" => "release",
            "old_beta" => "beta",
            "old_alpha" => "alpha",
            "snapshot" | "old_snapshot" => "snapshot",
            _ => "experiment",
        },
    }
}

fn catalog(mojang: &str, prism: &str) -> Option<Vec<Version>> {
    let mut all = BTreeMap::new();
    for source in [prism, mojang] {
        let manifest: Manifest = serde_json::from_str(source).ok()?;
        if manifest.versions.is_empty() {
            return None;
        }
        for row in manifest.versions {
            let Ok(date) = DateTime::parse_from_rfc3339(&row.time) else {
                continue;
            };
            let group = category(&row.id, &row.kind);
            all.insert(
                row.id.clone(),
                Version {
                    id: row.id,
                    group,
                    released: date.timestamp(),
                },
            );
        }
    }
    // The 2013 April Fools variants predate the official launcher manifest.
    for id in ["2.0 Blue", "2.0 Red", "2.0 Purple"] {
        all.entry(id.to_string()).or_insert_with(|| Version {
            id: id.into(),
            group: "april",
            released: 1364774400,
        });
    }
    let mut rows: Vec<_> = all.into_values().collect();
    rows.sort_by(|a, b| b.released.cmp(&a.released).then_with(|| a.id.cmp(&b.id)));
    Some(rows)
}

fn offline(name: &str) -> Option<String> {
    if !(3..=16).contains(&name.len())
        || !name.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_')
    {
        return None;
    }
    let mut hash = Md5::digest(format!("OfflinePlayer:{name}").as_bytes());
    hash[6] = (hash[6] & 15) | 0x30;
    hash[8] = (hash[8] & 63) | 0x80;
    let raw: String = hash.iter().map(|b| format!("{b:02x}")).collect();
    Some(format!(
        "{}-{}-{}-{}-{}",
        &raw[..8],
        &raw[8..12],
        &raw[12..16],
        &raw[16..20],
        &raw[20..]
    ))
}

fn result(s: Option<String>) -> *mut c_char {
    s.and_then(|s| CString::new(s).ok())
        .map_or(std::ptr::null_mut(), CString::into_raw)
}

// All incoming pointers are NUL-terminated strings owned by the UIKit caller.
#[no_mangle]
unsafe extern "C" fn xyo_catalog(m: *const c_char, p: *const c_char) -> *mut c_char {
    if m.is_null() || p.is_null() {
        return std::ptr::null_mut();
    }
    result(
        CStr::from_ptr(m)
            .to_str()
            .ok()
            .zip(CStr::from_ptr(p).to_str().ok())
            .and_then(|(a, b)| catalog(a, b))
            .and_then(|rows| serde_json::to_string(&rows).ok()),
    )
}
#[no_mangle]
unsafe extern "C" fn xyo_offline_uuid(n: *const c_char) -> *mut c_char {
    if n.is_null() {
        return std::ptr::null_mut();
    }
    result(CStr::from_ptr(n).to_str().ok().and_then(offline))
}
#[no_mangle]
unsafe extern "C" fn xyo_free_string(s: *mut c_char) {
    if !s.is_null() {
        drop(CString::from_raw(s));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn java_offline_player_vectors() {
        for (name, id) in [
            ("Steve", "5627dd98-e6be-3c21-b8a8-e92344183641"),
            ("Alex", "36532b5e-c442-3dbb-a24c-c7e55d0f979a"),
            ("Notch", "b50ad385-829d-3141-a216-7e7d7539ba7f"),
            ("steve", "53909932-f794-33c0-9329-948045a4c1ce"),
        ] {
            assert_eq!(offline(name).as_deref(), Some(id));
        }
        assert!(offline("a/b").is_none());
    }
    #[test]
    fn real_cache_covers_all_groups_and_orders_by_instant() {
        let rows = catalog(
            include_str!("../assets/launcher/mojang.json"),
            include_str!("../assets/launcher/prism.json"),
        )
        .unwrap();
        use std::collections::BTreeSet;
        let mut expected =
            BTreeSet::from(["2.0 Blue".into(), "2.0 Red".into(), "2.0 Purple".into()]);
        for source in [
            include_str!("../assets/launcher/mojang.json"),
            include_str!("../assets/launcher/prism.json"),
        ] {
            let source: Manifest = serde_json::from_str(source).unwrap();
            expected.extend(source.versions.into_iter().map(|entry| entry.id));
        }
        let actual: BTreeSet<_> = rows.iter().map(|row| row.id.clone()).collect();
        assert_eq!(actual.len(), rows.len(), "duplicate IDs in grid data");
        assert_eq!(actual, expected, "missing version from a shipped manifest");
        assert!(rows.windows(2).all(|w| w[0].released >= w[1].released));
        for group in [
            "release",
            "snapshot",
            "beta",
            "alpha",
            "experiment",
            "april",
        ] {
            assert!(rows.iter().any(|v| v.group == group));
        }
        for (id, group) in [
            ("26.3", "release"),
            ("26.1.1", "release"),
            ("1.RV-Pre1", "april"),
            ("26w14a", "april"),
            ("1.18_experimental-snapshot-7", "experiment"),
        ] {
            assert_eq!(
                rows.iter()
                    .filter(|v| v.id == id && v.group == group)
                    .count(),
                1
            );
        }
    }
}
