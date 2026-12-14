//! Bedrock has one shader library. It never reads Java instance or account fields.
use serde::Deserialize;
use std::ffi::{c_char, CStr};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Selection {
    selected: Option<String>,
    available: Vec<String>,
    runtime: bool,
    pending_id: Option<String>,
    active_id: Option<String>,
    presented: bool,
}

#[repr(u32)]
#[derive(Debug, PartialEq)]
enum Next {
    Invalid = 0,
    NoRuntime = 1,
    Missing = 2,
    Prepare = 3,
    Launch = 4,
    Disable = 5,
}
fn digest(value: &str) -> bool {
    value.len() == 64
        && value
            .bytes()
            .all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
}

impl Selection {
    fn decide(&self) -> Next {
        if self.presented != self.active_id.is_some()
            || self
                .selected
                .iter()
                .chain(&self.pending_id)
                .chain(&self.active_id)
                .chain(&self.available)
                .any(|id| !digest(id))
        {
            return Next::Invalid;
        }
        if self
            .selected
            .as_ref()
            .is_some_and(|id| !self.available.contains(id))
        {
            return Next::Missing;
        }
        if !self.runtime {
            return Next::NoRuntime;
        }
        match self.selected.as_ref() {
            None if self.pending_id.is_some() || self.active_id.is_some() => Next::Disable,
            None => Next::Launch,
            Some(id) if self.pending_id.as_ref().or(self.active_id.as_ref()) == Some(id) => {
                Next::Launch
            }
            Some(_) => Next::Prepare,
        }
    }
}

// The caller owns the NUL-terminated string for this synchronous call.
#[no_mangle]
unsafe extern "C" fn xyo_bedrock_next(json: *const c_char) -> u32 {
    if json.is_null() {
        return Next::Invalid as u32;
    }
    serde_json::from_slice::<Selection>(CStr::from_ptr(json).to_bytes())
        .map_or(Next::Invalid, |s| s.decide()) as u32
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{xyo_activate, xyo_start, Kind, Page, Screen};

    #[test]
    fn independent_from_java_and_instances() {
        let state = xyo_activate(xyo_start(2, 7, 0), Page::Bedrock as u32);
        let mut actions = vec![];
        let mut panels = vec![];
        let mut emit = |kind, id, _: &str, _: &str, _: &str| match kind {
            Kind::Tab => actions.push(id),
            Kind::Panel => panels.push(id),
            Kind::Hero => panic!("Java hero on Bedrock page"),
            _ => {}
        };
        Screen {
            state,
            emit: &mut emit,
        }
        .draw();
        assert_eq!(panels, [4]);
        assert_eq!(actions, [0, 4, 1]);
        assert_eq!((state.release, state.bookmarks), (2, 7));
        assert!(!Page::Bedrock.is_instance());
    }

    fn selection() -> Selection {
        Selection {
            selected: Some("a".repeat(64)),
            available: vec!["a".repeat(64), "b".repeat(64)],
            runtime: false,
            pending_id: None,
            active_id: None,
            presented: false,
        }
    }
    #[test]
    fn separate_library_requires_engine_and_correct_zip() {
        let mut s = selection();
        assert_eq!(s.decide(), Next::NoRuntime);
        s.runtime = true;
        assert_eq!(s.decide(), Next::Prepare);
        s.pending_id = s.selected.clone();
        assert_eq!(s.decide(), Next::Launch);
        s.selected = Some("b".repeat(64));
        assert_eq!(s.decide(), Next::Prepare);
        s.selected = None;
        assert_eq!(s.decide(), Next::Disable);
        s.pending_id = None;
        assert_eq!(s.decide(), Next::Launch);
    }
    #[test]
    fn deleted_or_invalid_pack_cannot_be_silently_replaced() {
        let mut s = selection();
        s.runtime = true;
        s.available.remove(0);
        assert_eq!(s.decide(), Next::Missing);
        s.selected = Some("../another-instance".into());
        assert_eq!(s.decide(), Next::Invalid);
        s.selected = None;
        s.presented = true;
        assert_eq!(s.decide(), Next::Invalid);
    }
    #[test]
    fn new_selection_takes_priority_over_last_presented_frame() {
        let mut s = selection();
        s.runtime = true;
        s.active_id = s.selected.clone();
        s.presented = true;
        assert_eq!(s.decide(), Next::Launch);
        s.pending_id = Some("b".repeat(64));
        assert_eq!(s.decide(), Next::Prepare);
        s.selected = s.pending_id.clone();
        assert_eq!(s.decide(), Next::Launch);
    }
}
