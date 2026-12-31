using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Reflection;
using System.Collections;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Management.Automation;
using System.Security.Principal;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using System.Web.Script.Serialization;

[assembly: AssemblyTitle("WinKit HB")]
[assembly: AssemblyCompany("Máy Tính Cường HB")]
#if SUPPORT_PREVIEW
[assembly: AssemblyVersion("1.0.0.27")]
#else
[assembly: AssemblyVersion("2.0.0.2")]
#endif

namespace HB {
internal sealed class Job {
    public Hashtable Target;
    public string Id,Name,Group,Desc,Defaults;
    public bool Selected,Disabled,Cache;
    public Job(string id,string title,string group,string desc="",string defaults=""){
        Id=id;Name=title;Group=group;Desc=desc;Defaults=defaults;
    }
    public bool Download => Id.StartsWith("app:") || new[]{"office","dx","unicode","fontfull"}.Contains(Id);
}
internal class Package { public string key{get;set;} public string name{get;set;} public string version{get;set;} public string type{get;set;} }
internal class Plan {
    public bool DriverChoiceSaved{get;set;}
    public string[] Pick{get;set;}=new string[0];
    public string[] Off{get;set;}=new string[0];
    public string Year{get;set;}="2021";
    public string Arch{get;set;}="64";
    public string Language{get;set;}="en-us";
    public string Edition{get;set;}="Volume";
    public bool Leave{get;set;}=true;
    public bool AutoKey{get;set;}=true;
}
partial class MainWindow:Window {
#if TECH
    internal static readonly bool Tech=true;
#else
    internal static readonly bool Tech=false;
#endif
    readonly static string Exe=Assembly.GetExecutingAssembly().Location;
    readonly static string Root=Path.GetDirectoryName(Exe);
    readonly static string Local=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"MayTinhCuongHB");
    readonly static string SavePath=Path.Combine(Root,"Config","HB.json");
    static string Read(string key){using(var r=new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream(key),Encoding.UTF8,true))return r.ReadToEnd();}
    static byte[] Bytes(string key){using(var f=Assembly.GetExecutingAssembly().GetManifestResourceStream(key))using(var m=new MemoryStream()){f.CopyTo(m);return m.ToArray();}}
    static JavaScriptSerializer Json=new JavaScriptSerializer();
    static bool Admin=>new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator);
    readonly List<Job> jobs=new List<Job>();
    readonly Dictionary<string,string[]> pages=new Dictionary<string,string[]>();
    readonly Hashtable opts=new Hashtable(StringComparer.OrdinalIgnoreCase);
    readonly Dictionary<string,string> statuses=new Dictionary<string,string>();
    readonly ConcurrentQueue<string> messages=new ConcurrentQueue<string>();
    readonly string[] groupOrder={"apps","office","runtime","fonts","drivers","canon","features","ui","perf","clean","system","check"};
    readonly string[] tabs={"Cơ bản","Văn phòng","Kế toán","Gaming","Tùy chỉnh"};
    readonly string[] groupHints={"Trình duyệt, liên lạc và tiện ích","Word, Excel, PowerPoint","Visual C++, .NET, DirectX, WebView2","Unicode, VNI và TCVN3","Windows Update · không lưu driver","Driver theo model máy in","Thành phần Windows tùy chọn","Desktop, thanh tác vụ và Explorer","Nguồn, ứng dụng và ổ SSD","Tệp tạm và ứng dụng cài sẵn","Ngày giờ, cập nhật, BitLocker và UAC","Phần cứng, driver và bản quyền"};
    readonly string[] glyph={"\uECA5","\uE8A5","\uE8B7","\uE8D2","\uE950","\uE749","\uE782","\uE790","\uE9D9","\uE74D","\uEA18","\uE9D5"};
    string Page="home";
    int Profile=1;
    bool leave=true;
    bool autoRestart=Tech, busy=false;
    string lastMode="install";
    Job[] running=new Job[0];
    int finished;
    readonly List<string> lines=new List<string>();
    readonly Job client=new Job("client","Để lại bản máy khách","client");
    static void WriteFile(string file,string data){
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        var tmp=file+Guid.NewGuid().ToString("N")+".tmp";
        File.WriteAllText(tmp,data,new UTF8Encoding(true));
        if(File.Exists(file))File.Replace(tmp,file,null);else File.Move(tmp,file);
    }
    void InitData(){
        pages["uninstall"]=new[]{"","Gỡ ứng dụng",""};
        string group=null;
        foreach(var row in Read("tasks.txt").Split(new[]{'\n','\r'},StringSplitOptions.RemoveEmptyEntries)){
            var f=row.Split('|');
            if(row[0]=='#'){group=f[0].Substring(1);pages.Add(group,f);continue;}
            jobs.Add(new Job(f[0],f[1],group,f[2],f.Length>3?f[3]:""));
        }
        var pkgs=Json.Deserialize<Package[]>(Read("catalog.json"));
        int i=jobs.FindIndex(x=>x.Group=="apps");
        foreach(var a in pkgs){
            if(new[]{"dx","unicode","Microsoft.OfficeDeploymentTool"}.Contains(a.key))continue;
            bool rt=a.key.StartsWith("Microsoft.") && a.key!="Microsoft.Teams";
            string use="";
            if(new[]{"Google.Chrome","VNGCorp.Zalo","lamquangminh.EVKey","RARLab.WinRAR","7zip.7zip","Foxit.FoxitReader","VideoLAN.VLC","Microsoft.VCRedist.2015+.x86","Microsoft.VCRedist.2015+.x64","Microsoft.EdgeWebView2Runtime","Microsoft.DotNet.DesktopRuntime.8"}.Contains(a.key))use="BOKG";
            if(new[]{"Zoom.Zoom","Microsoft.Teams","Google.GoogleDrive"}.Contains(a.key))use="OK";
            var desc="Bản tích hợp "+a.version+"  ·  "+a.key;
            if(a.key=="CocCoc.CocCoc"){desc="Bộ cài x64 tiếng Việt từ Cốc Cốc";use="BOKG";}
            if(a.key=="DucFabulous.UltraViewer"||a.key=="AnyDesk.AnyDesk")desc="Điều khiển từ xa · chỉ khi khách đồng ý";
            jobs.Insert(i++,new Job("app:"+a.key,a.name,rt?"runtime":"apps",desc,use));
        }
        jobs.Add(client);
        if(Tech){
            jobs.Add(new Job("wallpaper","Đặt hình nền Máy Tính Cường HB theo bản Windows","setup"));
            jobs.Add(new Job("setupManual","Quét lần cuối và chuyển Windows Update sang thông báo trước khi tải","setup"));
        }
        opts["Year"]="2021";opts["Arch"]="64";opts["Language"]="en-us";opts["Edition"]="Volume";
        opts["Force"]=false;opts["AutoKey"]=true;opts["Share"]="";opts["Printer"]="";opts["Iso"]="";opts["Inf"]="";
        foreach(string k in new[]{"vni","abc","fontcustom","esign","itax"})opts[k]="";
        if(Tech){
            opts["vni"]=Path.Combine(Root,"Fonts","VNI");opts["abc"]=Path.Combine(Root,"Fonts","TCVN3");opts["fontcustom"]=Path.Combine(Root,"Fonts","Custom");
            Preset(1);
            foreach(var j in jobs)j.Cache=j.Download&&j.Selected;
        }else{
            foreach(var j in jobs.Where(j=>j.Id=="wu"||j.Id=="optional"||j.Id=="rescan"))j.Selected=true;
        }
        if(jobs.GroupBy(j=>j.Id).Any(g=>g.Count()>1))throw new Exception("Trùng mã công việc.");
    }
    void Preset(int n){
        if(n==4){
            if(!File.Exists(SavePath)){Profile=4;return;}
            Apply(Json.Deserialize<Plan>(File.ReadAllText(SavePath)));return;
        }
        var c="BOKG"[n];
        foreach(var j in jobs){j.Selected=j.Defaults.Contains(c);j.Disabled=false;}
        Profile=n;
    }
    Plan Current()=>new Plan{DriverChoiceSaved=true,Pick=jobs.Where(j=>j.Selected).Select(j=>j.Id).ToArray(),Off=jobs.Where(j=>j.Disabled).Select(j=>j.Id).ToArray(),Year=(string)opts["Year"],Language=(string)opts["Language"],Arch=(string)opts["Arch"],Edition=(string)opts["Edition"],AutoKey=(bool)opts["AutoKey"],Leave=leave};
    void Apply(Plan p){
        foreach(var j in jobs){j.Selected=p.Pick.Contains(j.Id);j.Disabled=p.Off.Contains(j.Id);}
        if(!p.DriverChoiceSaved&&p.Pick.Contains("wu"))jobs.Single(j=>j.Id=="optional").Selected=true;
        opts["Year"]=p.Year;opts["Language"]=p.Language;opts["Arch"]=p.Arch;opts["Edition"]=p.Edition;opts["AutoKey"]=p.AutoKey;leave=p.Leave;Profile=4;
    }
    bool CanDeliver(string page)=>Tech&&new[]{"home","apps","office","drivers","canon","fonts","runtime","features"}.Contains(page);
    static int SetupOrder(Job j){
        switch(j.Id){
            case "restore":return -1;
            case "cleanPins":case "compactTray":return 89;
            case "startupTrim":return 81;
            case "scan":return 82;
            case "wu":case "optional":return 83;
            case "winpatch":return 84;
            case "rescan":return 85;
            case "setupUac":return 86;
            case "pending":return 87;
            case "setupManual":return 88;
            case "fontcheck":case "startup":case "checksecurity":return 90;
            case "client":return 100;
            default:return j.Group=="check"?90:0;
        }
    }
    Job[] JobsFor(string page){
        if(page=="log")return new Job[0];
        var js=jobs.Where(j=>page=="cache"?j.Cache&&j.Download:j.Selected&&(page=="home"?groupOrder.Contains(j.Group):j.Group==page)).ToList();
        if(CanDeliver(page)&&js.Any(j=>!new[]{"access","outlook","onenote"}.Contains(j.Id))){
            if(leave)js.Add(client);
            if(page=="home"){
                if(!js.Any(j=>j.Id=="fontfull"))js.Add(jobs.Single(j=>j.Id=="fontfull"));
                js.Add(jobs.Single(j=>j.Id=="wallpaper"));
                js.RemoveAll(j=>j.Id=="uacsettings");
                js.RemoveAll(j=>j.Id=="wuon"||j.Id=="wuoff"||j.Id=="wumanual");
                if(js.Any(j=>j.Id=="wu")&&js.Any(j=>j.Id=="winpatch")){
                    foreach(var id in new[]{"rescan","pending","setupManual"})
                        if(!js.Any(j=>j.Id==id))js.Add(jobs.Single(j=>j.Id==id));
                }
                js.Add(new Job("setupUac","Tắt UAC sau khi khởi động lại","setup"));
            }
        }
        return js.Where(j=>!new[]{"access","outlook","onenote"}.Contains(j.Id)).OrderBy(SetupOrder).ToArray();
    }
    Hashtable Request(Job[] js,string mode){
        var o=(Hashtable)opts.Clone();
        o["CatalogKey"]=Read("publisher.xml");
        if(js.Any(j=>j.Id=="fontfull"))o["FontManifest"]=Read("fonts-hb.json");
        o["Disable"]=js.Where(j=>j.Disabled).Select(j=>j.Id).ToArray();
        o["Extras"]=jobs.Where(j=>j.Selected && new[]{"outlook","access","onenote"}.Contains(j.Id)).Select(j=>j.Id).ToArray();
        return new Hashtable(StringComparer.OrdinalIgnoreCase){{"Tech",Tech},{"Options",o},{"Mode",mode},{"Root",Root},{"Packages",Read("catalog.json")},{"Tweaks",Read("tweaks.json")},{"Tasks",js.Select(j=>j.Id).ToArray()},{"Client",Tech&&js.Contains(client)?Bytes("client"):new byte[0]}};
    }
    static Hashtable Control()=>Hashtable.Synchronized(new Hashtable(StringComparer.OrdinalIgnoreCase){{"Cancel",false},{"Restart",false}});
    static string RunEngine(Hashtable req,Hashtable ctrl,ConcurrentQueue<string> q){
        using(var ps=PowerShell.Create()){
            ps.AddScript(Read("engine.ps1")).AddArgument(req).AddArgument(ctrl).AddArgument(q);
            var output=ps.Invoke();
            foreach(var e in ps.Streams.Warning)q.Enqueue("log|"+e.Message);
            if(ps.Streams.Error.Count>0)return string.Join("\n",ps.Streams.Error.Select(e=>e.ToString()));
        }
        return null;
    }
    [STAThread]
    public static int Main(string[] args){
        bool test=args.Length>0&&args[0]=="--verify";
        try{
            System.Net.ServicePointManager.SecurityProtocol=System.Net.SecurityProtocolType.Tls12;
            var app=new Application();
            var window=new MainWindow();
            if(test){
                var output=new List<string>();
                if(args.Contains("--update-test")||args.Contains("--online-test")){TestUpdate(args.Contains("--online-test"));output.Add("Update validation OK");}
                foreach(string p in window.pages.Keys.Concat(new[]{"home"}).Concat(Tech?new[]{"cache"}:new string[0])){
                    window.Render(p);window.Measure(new Size(1230,810));window.Arrange(new Rect(0,0,1230,810));window.UpdateLayout();
                    output.Add("UI "+p);
                }
                foreach(bool ready in new[]{true,false}){
                    window.restartReady=ready;
                    window.Render("log");
                    var buttons=window.main.Children.OfType<DockPanel>().SelectMany(panel=>panel.Children.OfType<Button>());
                    if(buttons.Any(b=>(b.Content as TextBlock)?.Text=="Khởi động lại ngay")!=ready)throw new Exception("Sai nút khởi động lại");
                }
                output.Add("Restart UI OK");
                var setup=window.JobsFor("home");
                if(!window.JobsFor("drivers").Any(j=>j.Id=="optional"))throw new Exception("Thiếu driver tùy chọn mặc định");
                var original=window.Current();
                window.Apply(new Plan{Pick=new[]{"wu"}});
                if(!window.JobsFor("drivers").Any(j=>j.Id=="optional"))throw new Exception("Thiếu driver tùy chọn trong cấu hình cũ");
                window.Apply(new Plan{DriverChoiceSaved=true,Pick=new[]{"wu"}});
                if(window.JobsFor("drivers").Any(j=>j.Id=="optional"))throw new Exception("Sai lựa chọn driver đã lưu");
                window.Apply(original);
#if TECH
                Wallpaper.TestImages();
                output.Add("Windows 10 / 11 wallpaper resources OK");
#endif
                if(setup.Count(j=>j.Id=="wallpaper")!=(Tech?1:0)||window.JobsFor("ui").Any(j=>j.Id=="wallpaper"))throw new Exception("Sai phạm vi hình nền");
                if(Tech){
                    var printer=window.jobs.First(j=>j.Id=="canon:2900");
                    window.running=setup;
                    foreach(var j in setup)window.statuses[j.Id]="done";
                    window.statuses["office"]="fail";
                    window.statuses.Remove("setupManual");
                    window.statuses.Remove("client");
                    window.statuses["canon:2900"]="warn";
                    var remaining=window.RemainingJobs();
                    if(new[]{"office","wu","winpatch","rescan","pending","canon:2900","setupManual","client"}.Any(id=>!remaining.Contains(id))||remaining.Contains("setupUac")||remaining.Contains("fontfull"))throw new Exception("Sai danh sách tiếp tục");
                    window.running=new Job[0];window.statuses.Clear();
                    printer.Selected=true;
                    if(!window.JobsFor("canon").SequenceEqual(new[]{printer,window.client}))throw new Exception("Thiếu bản khách khi cài Canon");
                    window.leave=false;
                    if(window.JobsFor("canon").Contains(window.client))throw new Exception("Chưa bỏ bàn giao");
                    window.leave=true;
                    for(int profile=0;profile<4;profile++){
                        window.Preset(profile);
                        var plan=window.JobsFor("home");
                        var order=plan.Select(j=>j.Id).ToList();
                        var sequence=new[]{"wu","optional","winpatch","rescan","setupUac","pending","setupManual","cleanPins","compactTray","info","client"};
                        if(!order.Where(sequence.Contains).SequenceEqual(sequence))throw new Exception("Sai thứ tự kiểm tra Windows Update và bàn giao");
                        if(plan.Count(j=>j.Id=="canon:2900")!=1)throw new Exception("Thiếu driver Canon 2900");
                        if(plan.Count(j=>j.Id=="region")!=1||plan.Count(j=>j.Id=="timesync")!=1)throw new Exception("Thiếu cấu hình vùng hoặc đồng bộ giờ");
                        if(!plan.Any(j=>j.Id=="cortanaOff")||plan.Any(j=>j.Id=="restoreOff"||j.Id=="restoreOn"))throw new Exception("Sai cấu hình Cortana hoặc System Restore");
                        if(new[]{"winpatch","fontfull","wallpaper","searchIcon","quietApps","cleanPins","client","desktop","networkicon","usericon","appicons","diagnosticMin","backgroundOff"}.Any(id=>plan.Count(j=>j.Id==id)!=1))throw new Exception("Thiếu bước Setup");
                        int trim=Array.FindIndex(plan,j=>j.Id=="startupTrim");
                        if(trim<0||plan.Skip(trim).Any(j=>j.Download)||!plan.Any(j=>j.Id=="app:lamquangminh.EVKey"))throw new Exception("Sai thứ tự khởi động");
                    }
                    window.Preset(1);
                }
                if(setup.Count(j=>j.Id=="setupUac")!=(Tech?1:0)||setup.Count(j=>j.Id=="setupManual")!=(Tech?1:0)||new[]{"drivers","system"}.Any(page=>window.JobsFor(page).Any(j=>j.Group=="setup")))throw new Exception("Sai phạm vi Setup");
                var all=window.jobs.Where(j=>Tech||j.Id!="client").Concat(setup.Where(j=>j.Id=="setupUac")).ToArray();
                var ctrl=Control();
                string error=RunEngine(window.Request(all,"preview"),ctrl,window.messages);
                output.Add("preview "+all.Length+" • ok "+window.messages.Count(m=>m.StartsWith("done|")));
                if(error!=null||window.messages.Count(m=>m.StartsWith("done|"))!=all.Length)throw new Exception(error+string.Join("\n",window.messages.Where(m=>m.Contains("dòng")||m.StartsWith("fail|"))));
                if(args.Contains("--readonly")){
                    window.messages.ClearQueue();
                    var safe=window.jobs.Where(j=>new[]{"info","disk","battery","pending","scan","fontcheck","startup"}.Contains(j.Id)).ToArray();
                    var err=RunEngine(window.Request(safe,"install"),ctrl,window.messages);
                    output.AddRange(window.messages.Select(m=>m.StartsWith("log|")&&!m.Contains("dòng")?"":m).Where(m=>m.Length>0));
                    if(err!=null||window.messages.Count(m=>m.StartsWith("done|"))!=safe.Length)
                        throw new Exception(err+string.Join("\n",output));
                }
                if(args.Contains("--inventory-test")){
                    var inventory=window.Inventory(out var warning);
                    if(inventory.Count==0)throw new Exception("Empty inventory "+warning);
                    output.Add("Inventory "+inventory.Count+" · Store "+inventory.Cast<Hashtable>().Count(h=>Val(h,"Kind")=="Store")+" · "+warning);
                    window.Render("uninstall");window.main.Children.Clear();window.footer.Children.Clear();
                    window.UninstallView(inventory);
                    window.UpdateLayout();
                    if(args.Contains("--render-uninstall"))window.Snapshot();
                }else if(args.Contains("--render")){
#if TECH
                    window.StudioTest(output);
#else
                    window.Render("home");
#endif
                    window.Snapshot();}
                File.WriteAllLines(Exe+".test.txt",output);
                return 0;
            }
            app.DispatcherUnhandledException+=(s,e)=>{MessageBox.Show(e.Exception.Message,"WinKit HB");e.Handled=true;};
            app.Run(window);return 0;
        }catch(Exception e){if(test)File.WriteAllText(Exe+".test.txt",e.ToString());else MessageBox.Show(e.ToString(),"WinKit HB");return 1;}
    }
}
static class QueueHelper{public static void ClearQueue(this ConcurrentQueue<string> q){while(q.TryDequeue(out _)){} }}
}
