using System;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Markup;
using System.Windows.Threading;
using System.Windows.Input;
using System.Threading;
using System.Threading.Tasks;
using System.Reflection;
using System.Diagnostics;
using System.Web.Script.Serialization;
using System.Globalization;
using System.ComponentModel;

[assembly: AssemblyTitle("MOTERRAIN Launcher")]
[assembly: AssemblyProduct("MOTERRAIN Launcher")]
[assembly: AssemblyVersion("1.0.6.0")]
[assembly: AssemblyFileVersion("1.0.6.0")]
internal sealed class Launcher {
    private static readonly string Root=AppDomain.CurrentDomain.BaseDirectory;
    private static readonly string Home=Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    private static readonly string Config=Path.Combine(Home,"APEX Launcher");
    private static readonly string Pref=Path.Combine(Config,"location.txt");
    private string galleryState=Path.Combine(Config,"last-car.txt");
    private string playtimePath=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
        "Godot","app_userdata","APEX Grand Prix","playtime");
    private long shownMinutes=-1;
    // Adopt a pre-rename installation when no explicit preference exists.
    private string dir=DefaultDirectory();
    private static string DefaultDirectory(){
        var legacy=Path.Combine(Home,"Programs","APEX Grand Prix");
        var current=Path.Combine(Home,"Programs","MOTERRAIN");
        return !File.Exists(Path.Combine(current,"APEXGrandPrix.exe")) && File.Exists(Path.Combine(legacy,"APEXGrandPrix.exe")) ? legacy : current;
    }
    private string Game { get {return Path.Combine(dir,"APEXGrandPrix.exe");} }
    private Window window;
    private Process active;
    private bool working, playing, selfBusy, closing, pausing;
    private string operation="check", phase="";
    private readonly Stopwatch timing = new Stopwatch();
    private long first;
    private DispatcherTimer watch;
    private readonly JavaScriptSerializer json=new JavaScriptSerializer();
    private T E<T>(string name) where T:class {return (T)window.FindName(name);}
    private TextBlock T(string name){return E<TextBlock>(name);}
    private Button B(string name){return E<Button>(name);}
    private static Stream Resource(string name){return typeof(Launcher).Assembly.GetManifestResourceStream(name);}
    private void Picture(string name,string resource){
        using(var stream=Resource(resource)){
            var img=new BitmapImage();
            img.BeginInit();img.CacheOption=BitmapCacheOption.OnLoad;img.StreamSource=stream;img.EndInit();img.Freeze();
            E<Image>(name).Source=img;
        }
    }
    public sealed class Car {
        public string id { get; set; }
        public string name { get; set; }
        public string klass { get; set; }
    }
    // Keep only the last ID, independent of the installed game and pilot.
    // Serialize simultaneous launches and never rotate on a status refresh.
    private Car NextCar(Car[] cars){
        int next=new Random().Next(cars.Length);
        try {
            Directory.CreateDirectory(Path.GetDirectoryName(galleryState));
            using(var state=new FileStream(galleryState,FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None)){
                if(state.Length<=128){
                    var bytes=new byte[state.Length];
                    string last=System.Text.Encoding.UTF8.GetString(bytes,0,state.Read(bytes,0,bytes.Length)).Trim();
                    int previous=Array.FindIndex(cars,c=>c.id==last);
                    if(previous>=0)next=(previous+1)%cars.Length;
                }
                var id=System.Text.Encoding.UTF8.GetBytes(cars[next].id);
                state.Position=0;state.Write(id,0,id.Length);state.SetLength(id.Length);
            }
        }catch(IOException){}catch(UnauthorizedAccessException){}
        return cars[next];
    }
    private void ShowCar(){
        Car car;
        using(var reader=new StreamReader(Resource("Fleet.json"))){
            car=NextCar(json.Deserialize<Car[]>(reader.ReadToEnd()));
        }
        Picture("Hero",car.id+".jpg");
        T("CarName").Text=String.Join(" ",car.name.ToUpperInvariant().ToCharArray());
        T("CarClass").Text=car.klass.ToUpperInvariant();
    }
    // Godot writes alternating little-endian millisecond totals, also when
    // started from the game shortcut. Never run a second clock in the UI.
    private static long Checkpoint(string path){
        if(!File.Exists(path))return 0;
        try {
            using(var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))
            using(var reader=new BinaryReader(file)){
                if(file.Length!=8)return 0;
                long ms=reader.ReadInt64();
                return ms>=0 && ms<=3155760000000L ? ms : 0;
            }
        }catch(IOException){return 0;}catch(UnauthorizedAccessException){return 0;}
    }
    private void RefreshPlaytime(){
        long minutes=Math.Max(Checkpoint(playtimePath+".0"),Checkpoint(playtimePath+".1"))/60000;
        if(minutes<=shownMinutes)return;
        shownMinutes=minutes;
        T("Playtime").Text=String.Format("{0} ч {1:00} мин",minutes/60,minutes%60);
    }
    private static string Size(long bytes){
        return bytes>=1000000000 ? (bytes/1000000000.0).ToString("0.00")+" ГБ" :
               bytes>=1000000 ? (bytes/1000000.0).ToString("0.#")+" МБ" : Math.Ceiling(bytes/1000.0)+" КБ";
    }
    private static string ETA(double sec){
        if(sec<1 || sec>86400)return "";
        return sec>=60 ? "   ·   ≈ "+Math.Ceiling(sec/60)+" мин" : "   ·   ≈ "+Math.Ceiling(sec)+" с";
    }
    private void ShowState(string title,string detail,string action,string glyph,string command,string color){
        T("State").Text=title;
        T("Detail").Text=detail;T("Detail").ToolTip=detail;
        if(phase=="install"){
            T("Detail").ToolTip="Изменить папку установки";
            T("Detail").Cursor=Cursors.Hand;
        }else T("Detail").Cursor=Cursors.Arrow;
        T("ActionText").Text=action;T("Glyph").Text=glyph;
        E<System.Windows.Shapes.Ellipse>("Signal").Fill=(Brush)new BrushConverter().ConvertFromString(color);
        operation=command;
        Controls();
    }
    private void Controls(){
        bool locked=working||playing||selfBusy;
        B("Action").IsEnabled=!selfBusy && !pausing && operation!="" && (!working||operation=="pause");
        B("Choose").IsEnabled=B("Check").IsEnabled=B("Upgrade").IsEnabled=!locked;
        B("Compatibility").IsEnabled=B("Repair").IsEnabled=!locked && File.Exists(Game);
        B("Open").IsEnabled=Directory.Exists(dir);
        T("Dir").Text=dir;T("Dir").ToolTip=dir;
    }
    public sealed class Data {
        public string running {get;set;} public string state {get;set;} public string revision {get;set;} public string version {get;set;}
        public long bytes {get;set;} public long full_bytes {get;set;} public long done {get;set;} public int percent {get;set;}
    }
    private const string Sand="#F4CE94", Mint="#78E4C0", Sky="#87C8FF", Orange="#FFAB71";
    private void Display(Data d){
        string old=phase;phase=d.state;
        if(!String.IsNullOrEmpty(d.version)&&d.revision!=null&&d.revision.Length>=8)
            T("Build").Text="Версия "+d.version+"   /   "+d.revision.Substring(0,8);
        E<Border>("Track").Visibility=Visibility.Collapsed;
        watch.Stop();
        if(pausing && working && phase!="current" && phase!="paused") return;
        switch(phase){
        case "checking":
            ShowState("Проверяем обновления","Связываемся с сервером MOTERRAIN","Проверка…","\uE72C","",Sand);break;
        case "scanning":
            ShowState("Сравниваем файлы","Ищем изменения в установленной игре","Проверка…","\uE9D5","",Sand);break;
        case "install":
            ShowState("Установить игру","Загрузка "+Size(d.bytes)+"   ·   "+dir,"Установить","\uE896","sync",Sand);break;
        case "available":
            ShowState("Доступно обновление",d.bytes==0 ? "Все данные уже на диске" : "Скачать "+Size(d.bytes)+"   ·   Полный размер "+Size(d.full_bytes),"Обновить","\uE896","sync",Sand);break;
        case "paused": case "resume":
            ShowState("Загрузка приостановлена","Полученные части сохранены на диске","Продолжить","\uE768","sync",Sand);break;
        case "resuming":
            ShowState("Проверяем загруженные части","Продолжим с последнего сохранённого блока","Проверка…","\uE9D5","",Sand);break;
        case "building":
            ShowState("Собираем обновление","Переносим готовые данные с диска","Установка…","\uE8B7","",Sand);break;
        case "verifying":
            ShowState("Проверяем целостность","Сверяем контрольную сумму всей игры","Проверка…","\uE9D5","",Sand);break;
        case "downloading":
            if(old!="downloading"){timing.Restart(); first=d.done;}
            double rate=(d.done-first)/Math.Max(.05,timing.Elapsed.TotalSeconds);
            string info=Size(d.done)+" из "+Size(d.bytes);
            if(timing.ElapsedMilliseconds>=450 && rate>0) info+="   ·   "+Size((long)rate)+"/с"+ETA((d.bytes-d.done)/rate);
            E<Border>("Track").Visibility=Visibility.Visible;
            E<Border>("Fill").Width=Math.Max(0,Math.Min(665,665.0*d.percent/100));
            ShowState((File.Exists(Game)?"Загрузка обновления":"Загрузка игры")+"   "+d.percent+" %",info,"Пауза","\uE769","pause",Sky);break;
        case "local_newer":
            T("Build").Text="Локальная сборка";
            ShowState("Установлена более новая версия","Откат заблокирован. Прогресс и файлы игры сохранены.","Играть","\uE768","play",Mint);break;
        case "current":
            ShowState("Игра готова","Установлена последняя версия","Играть","\uE768","play",Mint);break;
        case "playing":
            ShowState("Игра запущена","Обновление будет доступно после выхода из игры","В игре","\uE7FC","",Mint);break;
        case "busy":
            ShowState("Игра занята","Проверим обновления после выхода из игры","Проверить","\uE72C","check",Sky);
            watch.Start();break;
        case "offline":
            if(File.Exists(Game))ShowState("Сервер недоступен","Можно запустить установленную версию. Повторная проверка в настройках.","Играть","\uE768","play",Orange);
            else ShowState("Нет связи с сервером","Проверь подключение. Загруженные части сохранятся.","Повторить","\uE72C","check",Orange);
            break;
        default:
            string detail="Попробуй ещё раз или укажи другую папку в настройках.";
            if(phase=="invalid")detail="Данные не прошли проверку. Игра не заменена.";
            if(phase=="space")detail="Для временной копии игры освободи около 2 ГБ на диске.";
            if(phase=="readonly")detail="Нет доступа к папке. Выбери другую папку в настройках.";
            ShowState("Не удалось завершить операцию",detail,"Повторить","\uE72C","check",Orange);break;
        }
    }
    private Process Worker(string cmd){
        var info=new ProcessStartInfo(Path.Combine(Root,"ApexTransfer.exe"),cmd+" \""+dir+"\"");
        info.WorkingDirectory=Root;
        info.UseShellExecute=false; info.CreateNoWindow=true;
        info.RedirectStandardOutput=true;
        info.RedirectStandardInput=cmd!="play"&&cmd!="play-gl";
        info.StandardOutputEncoding=System.Text.Encoding.UTF8;
        return Process.Start(info);
    }
    private async void Self(bool install){
        if(selfBusy||closing)return;
        if(install){selfBusy=true;B("Upgrade").Content="Загрузка…";Controls();}
        try{
            using(var p=Worker(install?"self-update":"self-check")){
                string line=await p.StandardOutput.ReadLineAsync();
                await Task.Run(()=>p.WaitForExit());
                if(closing)return;
                if(p.ExitCode==0 && line!=null && json.Deserialize<Data>(line).state=="upgrade"){
                    if(install){
                        var start = new ProcessStartInfo(Path.Combine(Config,"cache","APEX-Launcher.exe"),"/SILENT /NORESTART /RETURN=1");
                        start.UseShellExecute=false;
                        Process.Start(start);window.Close();
                    } else B("Upgrade").Visibility=Visibility.Visible;
                }else if(install)B("Upgrade").Content="Повторить обновление";
            }
        }catch(Exception){if(install)B("Upgrade").Content="Повторить обновление";}
        finally{if(install){selfBusy=false;Controls();}}
    }
    private void WriteLicenses(){
        string target=Path.Combine(dir,"licenses");
        Directory.CreateDirectory(target);
        foreach(string name in new string[]{"Godot-LICENSE.txt","Inter-OFL.txt","GolosText-OFL.txt"}){
            string dest=Path.Combine(target,name);
            if(!File.Exists(dest))File.Copy(Path.Combine(Root,"licenses",name),dest);
        }
    }
    private async void Run(string cmd){
        if(working||playing||closing||selfBusy)return;
        working=true;pausing=false;
        E<Border>("Panel").Visibility=Visibility.Collapsed;
        Display(new Data{state="checking"});
        bool returned=false, automatic=false;
        try{
            if(cmd=="sync"||cmd=="repair")WriteLicenses();
            using(var p=Worker(cmd)){
                active=p;
                string line;
                while((line=await p.StandardOutput.ReadLineAsync())!=null){
                    if(closing)return;
                    Data d=json.Deserialize<Data>(line);
                    // Only automatically replace an intact game previously verified by this launcher.
                    automatic=cmd=="check" && d.state=="available" && !String.IsNullOrEmpty(d.running);
                    if(d.state=="playing"){
                        playing=true;working=false;
                        window.WindowState=WindowState.Minimized;
                    }
                    Display(d);
                }
                await Task.Run(()=>p.WaitForExit());
                returned=playing&&p.ExitCode==0;
                if(!returned && (phase=="checking"||phase=="downloading"||phase=="building"||phase=="verifying"||phase=="scanning"))
                    Display(new Data{state="failed"});
            }
        }catch(UnauthorizedAccessException){ Display(new Data{state="readonly"}); }
         catch(Exception){ Display(new Data{state="failed"}); }
        finally{
            active=null;working=false;pausing=false;
            if(playing && !closing){RefreshPlaytime();window.WindowState=WindowState.Normal;}
            playing=false;Controls();
        }
        if(automatic&&!closing)Run("sync");
        else if(returned&&!closing)Run("check");
    }
    private void Pause(){
        if(active==null||playing||pausing)return;
        try{pausing=true;active.StandardInput.WriteLine("pause");active.StandardInput.Flush();
            if(!closing)ShowState("Ставим на паузу","Сохраняем загруженные части","Пауза","\uE769","",Sand);
        }catch(Exception){pausing=false;}
    }
    private static string Clean(string path){
        if(String.IsNullOrWhiteSpace(path)||!Path.IsPathRooted(path))return null;
        var full=Path.GetFullPath(path).TrimEnd('\\','/');
        if(full.Length<3||full.StartsWith(@"\\")||full.Contains("\""))return null;
        return full;
    }
    private void Folder(){
        using(var browser=new System.Windows.Forms.FolderBrowserDialog()){
            browser.Description="Укажи папку игры или выбери место для установки MOTERRAIN";
            if(Directory.Exists(dir))browser.SelectedPath=dir;
            if(browser.ShowDialog()!=System.Windows.Forms.DialogResult.OK)return;
            try{
                string next=browser.SelectedPath;
                if(!File.Exists(Path.Combine(next,"APEXGrandPrix.exe")) && !String.Equals(Path.GetFileName(next),"MOTERRAIN",StringComparison.OrdinalIgnoreCase))
                    next=Path.Combine(next,"MOTERRAIN");
                next=Clean(next);
                if(next==null)throw new IOException();
                Directory.CreateDirectory(Config);File.WriteAllText(Pref,next);
                dir=next;T("Build").Text="Windows  x64";Run("check");
            }catch(Exception){Display(new Data{state="readonly"});}
        }
    }
    private void Build(){
        using(var stream=Resource("Window.xaml"))window=(Window)XamlReader.Load(stream);
        double scale=Math.Min(1,Math.Min((SystemParameters.WorkArea.Width-18)/1060,(SystemParameters.WorkArea.Height-20)/642));
        window.Width=1060*scale;window.Height=642*scale;
        Picture("Logo","Wordmark.png");Picture("GameTitle","Wordmark.png");ShowCar();
        RefreshPlaytime();
        var timeRefresh=new DispatcherTimer{Interval=TimeSpan.FromSeconds(5)};
        timeRefresh.Tick+=delegate{if(window.WindowState!=WindowState.Minimized)RefreshPlaytime();};
        window.Activated+=delegate{RefreshPlaytime();};
        window.Closed+=delegate{timeRefresh.Stop();};
        timeRefresh.Start();
        watch=new DispatcherTimer{Interval=TimeSpan.FromSeconds(6)};
        var refresh=new DispatcherTimer{Interval=TimeSpan.FromMinutes(3)};
        refresh.Tick+=delegate{
            if(!working&&!playing&&!closing&&!selfBusy&&(phase=="current"||phase=="offline"||phase=="local_newer")&&E<Border>("Panel").Visibility!=Visibility.Visible){
                Run("check");Self(false);
            }
        };
        refresh.Start();
        watch.Tick+=delegate{if(!working&&!playing&&E<Border>("Panel").Visibility!=Visibility.Visible)Run("check");};
        try{if(File.Exists(Pref))dir=Clean(File.ReadAllText(Pref))??dir;}catch(Exception){}
        E<Border>("Drag").MouseLeftButtonDown+=delegate(object sender,MouseButtonEventArgs e){if(e.LeftButton==MouseButtonState.Pressed)window.DragMove();};
        B("Action").Click+=delegate{if(operation=="pause")Pause();else if(operation!="")Run(operation);};
        B("Min").Click+=delegate{window.WindowState=WindowState.Minimized;};
        B("Quit").Click+=delegate{window.Close();};
        B("Settings").Click+=delegate{var panel=E<Border>("Panel");panel.Visibility=panel.Visibility==Visibility.Visible?Visibility.Collapsed:Visibility.Visible;};
        B("Back").Click+=delegate{E<Border>("Panel").Visibility=Visibility.Collapsed;};
        B("Open").Click+=delegate{if(Directory.Exists(dir))Process.Start("explorer.exe","\""+dir+"\"");};
        B("Choose").Click+=delegate{Folder();};
        T("Detail").MouseLeftButtonDown+=delegate{if(phase=="install"&&!working&&!selfBusy)Folder();};
        B("Repair").Click+=delegate{Run("repair");};
        B("Compatibility").Click+=delegate{Run("play-gl");};
        B("Check").Click+=delegate{Run("check");Self(false);};
        B("Upgrade").Click+=delegate{Self(true);};
        window.KeyDown+=delegate(object sender,KeyEventArgs e){if(e.Key==Key.Escape)E<Border>("Panel").Visibility=Visibility.Collapsed;};
        window.Closing+=delegate{closing=true;watch.Stop();if(!playing&&working)Pause();};
        Controls();
    }
    [STAThread] public static void Main(){
        CultureInfo.CurrentCulture=CultureInfo.GetCultureInfo("ru-RU");
        System.Windows.Media.RenderOptions.ProcessRenderMode=System.Windows.Interop.RenderMode.SoftwareOnly;
        try{
            var app=new Application();
            var ui=new Launcher();ui.Build();
            ui.window.ContentRendered+=delegate{ui.Run("check");ui.Self(false);};
            app.Run(ui.window);
        }catch(Exception ex){
            MessageBox.Show("Не удалось запустить лаунчер.\n"+ex.GetBaseException().Message,"MOTERRAIN Launcher");
        }
    }
}
