// WinUI 3 (the Windows App SDK): a ListView of 100,000 rows in three columns, scrolled as
// bench.nim's "list" scene (common.h): 8 pixels a frame for 600 frames after a second at rest, a
// step on each of the compositor's frames (CompositionTarget.Rendering). Its line of JSON on the
// standard output (and in bench.json beside the program).
//
// Visual Studio's "Blank App, Packaged (WinUI 3 in Desktop)" with its App.xaml and MainWindow
// removed and this file as its only source (DISABLE_XAML_GENERATED_MAIN defined), built for
// Release; or `dotnet new winui` from the WinUI templates, the same way.
using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Markup;
using Microsoft.UI.Xaml.Media;

public static class Program
{
    [STAThread]
    static void Main()
    {
        WinRT.ComWrappersSupport.InitializeComWrappers();
        Application.Start(_ => new BenchApp());
    }
}

public sealed class Line
{
    public string Time { get; init; } = "";
    public string Level { get; init; } = "";
    public string Message { get; init; } = "";
}

public sealed class BenchApp : Application
{
    const int Rows = 100_000, Frames = 600;
    Window window = null!;
    ListView list = null!;
    ScrollViewer? scroller;
    int phase, n;
    double firstMs, cpu0;
    DateTime restUntil;

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        Resources.MergedDictionaries.Add(new XamlControlsResources());
        // (the rows' texts made at the start, as a WinUI list is usually given them; the list makes
        // views for those shown only)
        var rows = Enumerable.Range(0, Rows).Select(i => new Line
        {
            Time = string.Format(CultureInfo.InvariantCulture, "12:{0:00}:{1:00}", i / 60 % 60, i % 60),
            Level = i % 7 == 0 ? "WARN" : "INFO",
            Message = $"Request {i} served in {i % 97} ms",
        }).ToList();
        list = new ListView
        {
            ItemsSource = rows,
            ItemTemplate = (DataTemplate)XamlReader.Load(
                "<DataTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'>" +
                "<StackPanel Orientation='Horizontal' Height='20'>" +
                "<TextBlock Width='90' Text='{Binding Time}'/><TextBlock Width='60' Text='{Binding Level}'/>" +
                "<TextBlock Text='{Binding Message}'/></StackPanel></DataTemplate>"),
        };
        window = new Window { Content = list };
        window.AppWindow.Resize(new Windows.Graphics.SizeInt32(800, 600));
        window.Activate();
        CompositionTarget.Rendering += Frame;
    }

    static ScrollViewer? Find(DependencyObject o)
    {
        if (o is ScrollViewer s) return s;
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(o); i++)
            if (Find(VisualTreeHelper.GetChild(o, i)) is ScrollViewer f) return f;
        return null;
    }

    void Frame(object? sender, object e)
    {
        var p = Process.GetCurrentProcess();
        switch (phase)
        {
            case 0:
                firstMs = (DateTime.Now - p.StartTime).TotalMilliseconds;
                restUntil = DateTime.Now.AddSeconds(1);
                phase = 1;
                break;
            case 1:
                if (DateTime.Now >= restUntil) { phase = 2; n = 0; cpu0 = p.TotalProcessorTime.TotalMilliseconds; }
                break;
            default:
                scroller ??= Find(list);
                scroller?.ChangeView(null, scroller.VerticalOffset + 8, null, true);
                if (++n >= Frames)
                {
                    p.Refresh();
                    var json = string.Format(CultureInfo.InvariantCulture,
                        "{{\"kit\":\"WinUI\",\"scene\":\"list\",\"startupMs\":{0:0},\"cpuMsPerFrame\":{1:0.000},\"peakKb\":{2}}}",
                        firstMs, (p.TotalProcessorTime.TotalMilliseconds - cpu0) / Frames, p.PeakWorkingSet64 / 1024);
                    Console.WriteLine(json);
                    File.WriteAllText(Path.Combine(AppContext.BaseDirectory, "bench.json"), json);
                    CompositionTarget.Rendering -= Frame;
                    Exit();
                }
                break;
        }
    }
}
