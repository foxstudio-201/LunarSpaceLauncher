use resvg::{tiny_skia, usvg};

fn paint(svg: &[u8], side: u32, rgba: &mut [u8]) -> bool {
    let Ok(tree) =
        usvg::Tree::from_data(svg, &usvg::Options::default(), &usvg::Resolvers::default())
    else {
        return false;
    };
    let Some(mut canvas) = tiny_skia::PixmapMut::from_bytes(rgba, side, side) else {
        return false;
    };
    canvas.fill(tiny_skia::Color::TRANSPARENT);
    let size = tree.size();
    let transform =
        tiny_skia::Transform::from_scale(side as f32 / size.width(), side as f32 / size.height());
    resvg::render(&tree, transform, &mut canvas);
    true
}

/// Renders a bundled duotone SVG to premultiplied RGBA at the requested screen scale.
///
/// # Safety
/// `svg` must point to `length` readable bytes, and `output` to `capacity`
/// disjoint writable bytes. Both buffers must remain valid for the call.
#[no_mangle]
pub unsafe extern "C" fn xyo_render_icon(
    svg: *const u8,
    length: usize,
    side: u32,
    output: *mut u8,
    capacity: usize,
) -> bool {
    if svg.is_null()
        || output.is_null()
        || !(1..=256).contains(&side)
        || !(1..=131072).contains(&length)
    {
        return false;
    }
    let needed = side as usize * side as usize * 4;
    if capacity != needed {
        return false;
    }
    let svg = unsafe { std::slice::from_raw_parts(svg, length) };
    let output = unsafe { std::slice::from_raw_parts_mut(output, needed) };
    paint(svg, side, output)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{fs, path::Path};
    #[test]
    fn every_bundled_glyph_has_both_visible_tones_and_transparency() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("assets/icons");
        let mut count = 0;
        for file in fs::read_dir(dir).unwrap() {
            let path = file.unwrap().path();
            if path.extension().and_then(|s| s.to_str()) != Some("svg") {
                continue;
            }
            for size in [48, 72] {
                let mut pixels = vec![0; size as usize * size as usize * 4];
                assert!(paint(&fs::read(&path).unwrap(), size, &mut pixels));
                let alphas: Vec<u8> = pixels.as_chunks::<4>().0.iter().map(|p| p[3]).collect();
                for tone in [0, 51, 255] {
                    assert!(
                        alphas.iter().filter(|&&a| a.abs_diff(tone) <= 1).count() >= 4,
                        "Missing tone {tone} in {}",
                        path.display()
                    );
                }
            }
            count += 1;
        }
        assert!(count > 0);
    }
}
