// The kit's `list` bench scene (tools/bench.nim) with egui, for docs/benchmarks.md.
use eframe::egui;
use std::time::{Duration, Instant};

const FRAMES: usize = 600;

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

struct Bench {
    frame: usize,
    start: Option<(f64, Instant)>,
    gaps: Vec<f64>,
    last: Option<Instant>,
    offset: f32,
    started: Instant,
    first_ms: Option<f64>,
}

impl eframe::App for Bench {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        if self.first_ms.is_none() {
            self.first_ms = Some(self.started.elapsed().as_secs_f64() * 1000.0);
        }
        // (two seconds at rest first, as the kit's scenes: the window settled)
        if self.start.is_none() && self.started.elapsed() > Duration::from_secs(2) {
            self.start = Some((cpu_seconds(), Instant::now()));
        }
        egui::CentralPanel::default().show(ctx, |ui| {
            let row_h = 20.0;
            let mut area = egui::ScrollArea::vertical().auto_shrink(false);
            if self.start.is_some() {
                self.offset += 8.0;
                area = area.vertical_scroll_offset(self.offset);
            }
            area.show_rows(ui, row_h, 100_000, |ui, rows| {
                for r in rows {
                    ui.horizontal(|ui| {
                        ui.add_sized([120.0, row_h], egui::Label::new(format!("Row {}", r)));
                        ui.add_sized([160.0, row_h], egui::Label::new(format!("Item {}", r * 7 % 1000)));
                        ui.add_sized([120.0, row_h], egui::Label::new(format!("{:.2}", r as f64 * 0.37)));
                    });
                }
            });
        });
        if let Some((cpu0, _)) = self.start {
            let now = Instant::now();
            if let Some(l) = self.last {
                self.gaps.push((now - l).as_secs_f64() * 1000.0);
            }
            self.last = Some(now);
            self.frame += 1;
            if self.frame >= FRAMES {
                let mut g = self.gaps.clone();
                g.sort_by(|a, b| a.partial_cmp(b).unwrap());
                let cpu = (cpu_seconds() - cpu0) * 1000.0 / FRAMES as f64;
                // (0.99.25: also as bench/native/common.h names them -- startupMs, peakKb --
                // for tools/benchnative.py)
                println!(
                    "{{\"kit\":\"egui\",\"scene\":\"list\",\"cpuMsPerFrame\":{:.3},\"medianMs\":{:.2},\"p99Ms\":{:.2},\"maxRssMb\":{:.1},\"firstFrameMs\":{:.0},\"startupMs\":{:.0},\"peakKb\":{:.0}}}",
                    cpu,
                    g[g.len() / 2],
                    g[(g.len() as f64 * 0.99) as usize],
                    max_rss_mb(),
                    self.first_ms.unwrap_or(0.0),
                    self.first_ms.unwrap_or(0.0),
                    max_rss_mb() * 1024.0
                );
                std::process::exit(0);
            }
        }
        ctx.request_repaint_after(Duration::from_millis(16));
    }
}

fn main() -> eframe::Result {
    // (0.99.25: from the program's start, as the others count it -- not from the app made, after
    // the window: 2 ms said so)
    let started = Instant::now();
    let opts = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default().with_inner_size([800.0, 600.0]),   // (0.99.25: the kit's bench's)
        vsync: false,
        ..Default::default()
    };
    eframe::run_native(
        "egui list",
        opts,
        Box::new(move |_| {
            Ok(Box::new(Bench {
                frame: 0,
                start: None,
                gaps: vec![],
                last: None,
                offset: 0.0,
                started,
                first_ms: None,
            }))
        }),
    )
}
