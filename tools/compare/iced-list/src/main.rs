// The kit's `list` bench scene (tools/bench.nim) with iced, for docs/benchmarks.md.
use iced::widget::{column, container, row, text};
use iced::{window, Element, Length, Subscription, Task};
use std::time::{Duration, Instant};

const FRAMES: usize = 600;
const ROWS: usize = 100_000;
const ROW_H: f32 = 20.0;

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
    start: Option<f64>,
    gaps: Vec<f64>,
    last: Option<Instant>,
    offset: f32,
    started: Instant,
    first_ms: Option<f64>,
}

#[derive(Debug, Clone)]
enum Message {
    Frame(Instant),
}

fn boot() -> (Bench, Task<Message>) {
    (
        Bench { frame: 0, start: None, gaps: vec![], last: None, offset: 0.0, started: Instant::now(), first_ms: None },
        Task::none(),
    )
}

fn update(b: &mut Bench, m: Message) -> Task<Message> {
    let Message::Frame(now) = m;
    if b.first_ms.is_none() {
        b.first_ms = Some(b.started.elapsed().as_secs_f64() * 1000.0);
    }
    // (two seconds at rest first, as the kit's scenes: the window settled)
    if b.start.is_none() {
        if b.started.elapsed() > Duration::from_secs(2) {
            b.start = Some(cpu_seconds());
        }
        return Task::none();
    }
    b.offset += 8.0;
    if let Some(l) = b.last {
        b.gaps.push((now - l).as_secs_f64() * 1000.0);
    }
    b.last = Some(now);
    b.frame += 1;
    if b.frame >= FRAMES {
        let mut g = b.gaps.clone();
        g.sort_by(|a, c| a.partial_cmp(c).unwrap());
        let cpu = (cpu_seconds() - b.start.unwrap()) * 1000.0 / FRAMES as f64;
        println!(
            "{{\"kit\":\"iced\",\"scene\":\"list\",\"cpuMsPerFrame\":{:.3},\"medianMs\":{:.2},\"p99Ms\":{:.2},\"maxRssMb\":{:.1},\"firstFrameMs\":{:.0}}}",
            cpu,
            g[g.len() / 2],
            g[(g.len() as f64 * 0.99) as usize],
            max_rss_mb(),
            b.first_ms.unwrap_or(0.0)
        );
        std::process::exit(0);
    }
    Task::none()
}

fn view(b: &Bench) -> Element<'_, Message> {
    // (the rows in view laid out and drawn, a row at a time -- iced has no list that makes only
    // what shows: as silky's, the program says which)
    let first = ((b.offset / ROW_H) as usize) % (ROWS - 26);
    let mut rows = column![].spacing(0);
    for r in first..first + 26 {
        rows = rows.push(
            row![
                container(text(format!("Row {}", r))).width(120),
                container(text(format!("Item {}", r * 7 % 1000))).width(160),
                container(text(format!("{:.2}", r as f64 * 0.37))).width(120),
            ]
            .height(ROW_H),
        );
    }
    container(rows).width(Length::Fill).height(Length::Fill).into()
}

fn subscription(_: &Bench) -> Subscription<Message> {
    window::frames().map(Message::Frame)
}

fn main() -> iced::Result {
    iced::application(boot, update, view)
        .subscription(subscription)
        .window_size((640.0, 480.0))
        .title("iced list")
        .run()
}
