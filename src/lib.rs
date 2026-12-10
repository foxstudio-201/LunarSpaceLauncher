mod icons;
use std::ffi::{c_char, c_void, CString};

#[repr(u32)]
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Page {
    Library,
    Versions,
    Home,
    Settings,
    Studio,
}

use Page::*;
const PAGES: [(Page, &str, &str); 5] = [
    (Library, "Thư viện", "bookmarks"),
    (Versions, "Phiên bản", "stack"),
    (Home, "Trang chủ", "house"),
    (Settings, "Cài đặt", "sliders-horizontal"),
    (Studio, "XyoStudio", "info"),
];

struct Release {
    id: &'static str,
    title: &'static str,
    icon: &'static str,
}

const RELEASES: [Release; 3] = [
    Release {
        id: "1.21.1",
        title: "Tricky Trials",
        icon: "cube",
    },
    Release {
        id: "1.20.1",
        title: "Trails & Tales",
        icon: "leaf",
    },
    Release {
        id: "1.19.4",
        title: "The Wild Update",
        icon: "mountains",
    },
];

const PICK: u32 = 100;
const BOOKMARK: u32 = 200;
const MOTION: u32 = 201;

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
        release: if release < RELEASES.len() as u32 {
            release
        } else {
            0
        },
        bookmarks: bookmarks & ((1 << RELEASES.len()) - 1),
        reduced_motion: u32::from(reduced_motion != 0),
    }
}

#[no_mangle]
pub extern "C" fn xyo_activate(mut state: State, action: u32) -> State {
    match action {
        n if n < PAGES.len() as u32 => state.page = n,
        n if (PICK..PICK + RELEASES.len() as u32).contains(&n) => {
            state.release = n - PICK;
            state.page = Home as u32;
        }
        BOOKMARK if state.release < RELEASES.len() as u32 => state.bookmarks ^= 1 << state.release,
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
    Primary,
    Developer,
    Note,
}
use Kind::*;

struct Screen<'a> {
    state: State,
    emit: &'a mut dyn FnMut(Kind, u32, &str, &str, &str),
}

impl Screen<'_> {
    fn draw(&mut self) {
        let page = PAGES
            .get(self.state.page as usize)
            .map(|p| p.0)
            .unwrap_or(Home);
        for (tab, label, icon) in PAGES {
            (self.emit)(Tab, tab as u32, label, "", icon);
        }
        let selected = self.state.release as usize;
        let release = &RELEASES[selected];
        match page {
            Home => {
                (self.emit)(Heading, 0, "Xyo Launcher", "", "");
                (self.emit)(Hero, 0, "Minecraft", "Java Edition", "");
                (self.emit)(Section, 0, "Phiên bản đang chọn", "", "");
                self.release_row(selected, true);
                (self.emit)(Primary, Versions as u32, "Chọn phiên bản", "", "stack");
                let saved = self.state.bookmarks & (1 << selected) != 0;
                let (title, icon) = if saved {
                    ("Bỏ lưu phiên bản", "minus-circle")
                } else {
                    ("Lưu vào thư viện", "bookmark-simple")
                };
                (self.emit)(Row, BOOKMARK, title, release.id, icon);
            }
            Versions => {
                (self.emit)(Heading, 0, "Phiên bản", "", "");
                (self.emit)(
                    Note,
                    0,
                    "Chọn phiên bản để hiển thị trên trang chủ.",
                    "",
                    "",
                );
                for index in 0..RELEASES.len() {
                    self.release_row(index, false);
                }
            }
            Library => {
                (self.emit)(Heading, 0, "Thư viện", "", "");
                if self.state.bookmarks == 0 {
                    (self.emit)(Note, 0, "Thư viện trống. Chọn một phiên bản rồi nhấn “Lưu vào thư viện” trên trang chủ.", "", "");
                    (self.emit)(Primary, Versions as u32, "Xem phiên bản", "", "stack");
                } else {
                    (self.emit)(Section, 0, "Phiên bản đã lưu", "", "");
                    for index in 0..RELEASES.len() {
                        if self.state.bookmarks & (1 << index) != 0 {
                            self.release_row(index, false);
                        }
                    }
                }
            }
            Settings => {
                (self.emit)(Heading, 0, "Cài đặt", "", "");
                (self.emit)(Section, 0, "Giao diện", "", "");
                let value = if self.state.reduced_motion != 0 {
                    "Đã bật"
                } else {
                    "Theo cài đặt iPhone"
                };
                (self.emit)(Row, MOTION, "Giảm chuyển động", value, "person-simple-walk");
                (self.emit)(Row, Studio as u32, "Nhà phát triển", "XyoStudio", "info");
            }
            Studio => {
                (self.emit)(Heading, 0, "Nhà phát triển", "", "");
                (self.emit)(
                    Developer,
                    0,
                    "XyoStudio",
                    "Xyo Launcher cho Minecraft Java Edition trên iPhone.",
                    "",
                );
                (self.emit)(Section, 0, "Thông tin ứng dụng", "", "");
                (self.emit)(
                    Note,
                    0,
                    concat!("Xyo Launcher  ·  ", env!("CARGO_PKG_VERSION")),
                    "",
                    "",
                );
            }
        }
    }

    fn release_row(&mut self, index: usize, home: bool) {
        let release = &RELEASES[index];
        let action = if home {
            Versions as u32
        } else {
            PICK + index as u32
        };
        let title = format!("Minecraft {}", release.id);
        (self.emit)(Row, action, &title, release.title, release.icon);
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
        page: state.page,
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
    fn choose_save_reopen_and_remove() {
        let state = xyo_activate(xyo_start(0, 0, 0), PICK + 1);
        assert_eq!(state.page, Home as u32);
        assert_eq!(state.release, 1);
        let saved = xyo_activate(state, BOOKMARK);
        let reopened = xyo_start(saved.release, saved.bookmarks, 0);
        assert_eq!(reopened.bookmarks, 2);
        assert_eq!(xyo_activate(reopened, BOOKMARK).bookmarks, 0);
    }

    #[test]
    fn all_sections_render_and_restored_values_are_bounded() {
        let state = xyo_start(u32::MAX, u32::MAX, 0);
        assert_eq!((state.release, state.bookmarks), (0, 7));
        for (page, _, _) in PAGES {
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
            assert_eq!((tabs, headings), (5, 1));
        }
        assert_eq!(xyo_activate(state, MOTION).reduced_motion, 1);
    }
}
