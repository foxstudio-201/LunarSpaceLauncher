mod catalog;
mod icons;
#[cfg(feature = "bedrock")]
mod bedrock;
use std::ffi::{c_char, c_void, CString};

#[repr(u32)]
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Page {
    Home = 0,
    Versions = 1,
    Settings = 2,
    Accounts = 3,
    #[cfg(feature = "bedrock")]
    Bedrock = 4,
    InstanceLog = 10,
    InstanceMods = 11,
    InstanceShaders = 12,
    InstanceResourcepacks = 13,
    InstanceSettings = 14,
}

use Page::*;

const LAUNCHER_TABS: &[(Page, &str, &str)] = &[
    (Home, "Trang chủ", "house"),
    #[cfg(feature = "bedrock")]
    (Bedrock, "Minecraft Bedrock", "cube"),
    (Versions, "Danh sách instance", "stack"),
];

const INSTANCE_TABS: [(Page, &str, &str); 6] = [
    (Home, "Trang chủ", "house"),
    (InstanceLog, "Console Log", "terminal-window"),
    (InstanceMods, "Mod", "puzzle-piece"),
    (InstanceShaders, "Shader Pack", "sparkle"),
    (InstanceResourcepacks, "Resource Pack", "package"),
    (InstanceSettings, "Cài đặt instance", "sliders-horizontal"),
];

const MOTION: u32 = 201;

impl Page {
    fn from_u32(v: u32) -> Option<Self> {
        match v {
            0 => Some(Home),
            1 => Some(Versions),
            2 => Some(Settings),
            3 => Some(Accounts),
            #[cfg(feature = "bedrock")]
            4 => Some(Bedrock),
            10 => Some(InstanceLog),
            11 => Some(InstanceMods),
            12 => Some(InstanceShaders),
            13 => Some(InstanceResourcepacks),
            14 => Some(InstanceSettings),
            _ => None,
        }
    }

    fn is_instance(self) -> bool {
        matches!(
            self,
            InstanceLog
                | InstanceMods
                | InstanceShaders
                | InstanceResourcepacks
                | InstanceSettings
        )
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct State {
    page: u32,
    release: u32,
    bookmarks: u32,
    reduced_motion: u32,
}

#[no_mangle]
pub extern "C" fn xyo_start(release: u32, bookmarks: u32, reduced_motion: u32) -> State {
    State {
        page: Home as u32,
        release: if release < 3 { release } else { 0 },
        bookmarks: bookmarks & 7,
        reduced_motion: u32::from(reduced_motion != 0),
    }
}

#[no_mangle]
pub extern "C" fn xyo_activate(mut state: State, action: u32) -> State {
    match action {
        n if Page::from_u32(n).is_some() => state.page = n,
        MOTION => state.reduced_motion ^= 1,
        _ => {}
    }
    state
}

// The native visitor consumes all strings synchronously and copies them into UIKit.
pub type Visitor =
    extern "C" fn(*mut c_void, u32, u32, *const c_char, *const c_char, *const c_char);

#[repr(u32)]
enum Kind {
    Tab,
    Heading,
    Hero,
    Section,
    Row,
    // Reserved ABI slot from the original native renderer.
    #[allow(dead_code)]
    Primary,
    Developer,
    #[allow(dead_code)]
    Note,
    Panel,
}
use Kind::*;

struct Screen<'a> {
    state: State,
    emit: &'a mut dyn FnMut(Kind, u32, &str, &str, &str),
}

impl Screen<'_> {
    fn draw(&mut self) {
        let page = Page::from_u32(self.state.page).unwrap_or(Home);
        let tabs: &[(Page, &str, &str)] = if page.is_instance() {
            &INSTANCE_TABS
        } else {
            LAUNCHER_TABS
        };
        for &(tab, label, icon) in tabs {
            (self.emit)(Tab, tab as u32, label, "", icon);
        }
        let heading = match page {
            Home => "Xyo Launcher",
            Versions => "Danh sách instance",
            Settings => "Cài đặt",
            Accounts => "Tài khoản",
            #[cfg(feature = "bedrock")]
            Bedrock => "Minecraft Bedrock",
            InstanceLog => "Console Log",
            InstanceMods => "Mod",
            InstanceShaders => "Shader Pack",
            InstanceResourcepacks => "Resource Pack",
            InstanceSettings => "Cài đặt instance",
        };
        (self.emit)(Heading, page as u32, heading, "", "");
        if page == Home {
            (self.emit)(Hero, 0, "Minecraft", "Java Edition", "");
        } else {
            (self.emit)(Panel, page as u32, "", "", "");
        }
        if page == Settings {
            let value = if self.state.reduced_motion != 0 {
                "Đã bật"
            } else {
                "Theo cài đặt iPhone"
            };
            (self.emit)(Section, 0, "Giao diện", "", "");
            (self.emit)(Row, MOTION, "Giảm chuyển động", value, "person-simple-walk");
            (self.emit)(
                Developer,
                0,
                "XyoStudio",
                concat!("Xyo Launcher · ", env!("CARGO_PKG_VERSION")),
                "",
            );
        }
    }
}

#[no_mangle]
pub extern "C" fn xyo_render(state: State, context: *mut c_void, visitor: Visitor) {
    let mut emit = |kind: Kind, action, title: &str, detail: &str, icon: &str| {
        let parts =
            [title, detail, icon].map(|s| CString::new(s).expect("static UI text contains NUL"));
        visitor(
            context,
            kind as u32,
            action,
            parts[0].as_ptr(),
            parts[1].as_ptr(),
            parts[2].as_ptr(),
        );
    };
    let state = State {
        page: Page::from_u32(state.page).map_or(Home as u32, |p| p as u32),
        ..xyo_start(state.release, state.bookmarks, state.reduced_motion)
    };
    Screen {
        state,
        emit: &mut emit,
    }
    .draw();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn launcher_and_instance_modes_render_expected_tabs() {
        let state = xyo_start(u32::MAX, u32::MAX, 0);
        assert_eq!((state.release, state.bookmarks), (0, 7));

        for &(page, _, _) in LAUNCHER_TABS {
            let mut tabs = 0;
            let mut headings = 0;
            let mut emit = |kind, _, _: &str, _: &str, _: &str| match kind {
                Tab => tabs += 1,
                Heading => headings += 1,
                _ => {}
            };
            Screen {
                state: xyo_activate(state, page as u32),
                emit: &mut emit,
            }
            .draw();
            assert_eq!((tabs, headings), (LAUNCHER_TABS.len(), 1));
        }

        for page in [Settings, Accounts] {
            let mut tabs = 0;
            let mut headings = 0;
            let mut emit = |kind, _, _: &str, _: &str, _: &str| match kind {
                Tab => tabs += 1,
                Heading => headings += 1,
                _ => {}
            };
            Screen {
                state: xyo_activate(state, page as u32),
                emit: &mut emit,
            }
            .draw();
            assert_eq!((tabs, headings), (LAUNCHER_TABS.len(), 1));
        }

        for (page, _, _) in INSTANCE_TABS.iter().skip(1) {
            let mut tabs = 0;
            let mut headings = 0;
            let mut emit = |kind, _, _: &str, _: &str, _: &str| match kind {
                Tab => tabs += 1,
                Heading => headings += 1,
                _ => {}
            };
            Screen {
                state: xyo_activate(state, *page as u32),
                emit: &mut emit,
            }
            .draw();
            assert_eq!((tabs, headings), (6, 1));
        }

        assert_eq!(xyo_activate(state, MOTION).reduced_motion, 1);
    }
}
