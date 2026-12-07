// The kit's `list` bench scene (tools/bench.nim) with Slint, for docs/benchmarks.md.
use slint::{Model, ModelRc, SharedString, VecModel};
use std::cell::RefCell;
use std::rc::Rc;
use std::time::{Duration, Instant};

const FRAMES: usize = 600;
const ROWS: usize = 100_000;

slint::slint! {
    import { ListView } from "std-widgets.slint";
    export component Bench inherits Window {
        width: 640px;
        height: 480px;
        title: "Slint list";
        in property <[[string]]> rows;
        in-out property <length> scroll-y <=> list.viewport-y;
        list := ListView {
            for r in root.rows: HorizontalLayout {
                height: 20px;
                Text { width: 120px; text: r[0]; }
                Text { width: 160px; text: r[1]; }
                Text { width: 120px; text: r[2]; }
            }
        }
    }
}

fn cpu_seconds() -> f64 {
    let mut u: libc::rusage = unsafe { std::mem::zeroed() };
    unsafe { libc::getrusage(libc::RUSAGE_SELF, &mut u) };
    u.ru_utime.tv_sec as f64 + u.ru_utime.tv_usec as f64 / 1e6 + u.ru_stime.tv_sec as f64
        + u.ru_stime.tv_usec as f64 / 1e6
}

fn max_rss_mb() -> f64 {
    let mut u: libc::rusage = unsafe { std::mem::zeroed() };
    unsafe { libc::getrusage(libc::RUSAGE_SELF, &mut u) };
    u.ru_maxrss as f64 / 1024.0
}

/// (the rows' texts made as they are asked for -- the ListView asks only for those in view)
struct Rows;
impl Model for Rows {
    type Data = ModelRc<SharedString>;
    fn row_count(&self) -> usize { ROWS }
    fn row_data(&self, r: usize) -> Option<Self::Data> {
        if r >= ROWS { return None; }
        Some(ModelRc::new(VecModel::from(vec![
            SharedString::from(format!("Row {}", r)),
            SharedString::from(format!("Item {}", r * 7 % 1000)),
            SharedString::from(format!("{:.2}", r as f64 * 0.37)),
        ])))
    }
    fn model_tracker(&self) -> &dyn slint::ModelTracker { &() }
}

struct State {
    frame: usize,
    start: Option<f64>,
    gaps: Vec<f64>,
    last: Option<Instant>,
    started: Instant,
    first_ms: Option<f64>,
}

fn main() -> Result<(), slint::PlatformError> {
    let ui = Bench::new()?;
    ui.set_rows(ModelRc::new(Rows));
    let st = Rc::new(RefCell::new(State {
        frame: 0, start: None, gaps: vec![], last: None, started: Instant::now(), first_ms: None,
    }));
    let weak = ui.as_weak();
    let s2 = st.clone();
    // (the frames drawn, where the renderer says: what the ticks made)
    let drawn = Rc::new(RefCell::new(0usize));
    let d2 = drawn.clone();
    let _ = ui.window().set_rendering_notifier(move |state, _| {
        if matches!(state, slint::RenderingState::AfterRendering) { *d2.borrow_mut() += 1; }
    });
    let d3 = drawn.clone();
    // (a frame asked every 16 ms, as the kit's scenes are -- each moving the list on, which Slint
    // draws again; its software renderer has no notice of a frame drawn to count them by)
    let timer = slint::Timer::default();
    timer.start(slint::TimerMode::Repeated, Duration::from_millis(16), move || {
        let mut s = s2.borrow_mut();
        if s.first_ms.is_none() { s.first_ms = Some(s.started.elapsed().as_secs_f64() * 1000.0); }
        let ui = match weak.upgrade() { Some(u) => u, None => return };
        if s.start.is_none() {
            if s.started.elapsed() > Duration::from_secs(2) { s.start = Some(cpu_seconds()); }
            return;
        }
        let now = Instant::now();
        if let Some(l) = s.last { s.gaps.push((now - l).as_secs_f64() * 1000.0); }
        s.last = Some(now);
        s.frame += 1;
        if s.frame == 1 { *d3.borrow_mut() = 0; }
        if s.frame >= FRAMES {
            eprintln!("slint-list: {} frames drawn for {} asked (where the renderer says)", *d3.borrow(), FRAMES);
            let mut g = s.gaps.clone();
            g.sort_by(|a, c| a.partial_cmp(c).unwrap());
            let cpu = (cpu_seconds() - s.start.unwrap()) * 1000.0 / FRAMES as f64;
            println!(
                "{{\"kit\":\"slint\",\"scene\":\"list\",\"cpuMsPerFrame\":{:.3},\"medianMs\":{:.2},\"p99Ms\":{:.2},\"maxRssMb\":{:.1},\"firstFrameMs\":{:.0}}}",
                cpu, g[g.len() / 2], g[(g.len() as f64 * 0.99) as usize], max_rss_mb(),
                s.first_ms.unwrap_or(0.0)
            );
            std::process::exit(0);
        }
        let y = ui.get_scroll_y();
        ui.set_scroll_y(y - 8.0);
    });
    ui.run()
}
