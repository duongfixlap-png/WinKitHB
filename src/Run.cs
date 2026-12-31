using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Collections;
using System.Diagnostics;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using Microsoft.Win32;

namespace HB{
partial class MainWindow {
    Hashtable control;
    bool allowRestart,restartReady;
    DispatcherTimer timer;
    string taskName="",previous="home";
    string Handoff=>Path.Combine(Local,Tech?"technician.plan":"customer.plan");
    string LogText=>string.Join(Environment.NewLine,lines);
    void Elevate(bool keep){
        if(Admin)return;
        var launch=new ProcessStartInfo(Exe,"--reopen "+Page+(Tech&&autoRestart?" --restartSelected":"")){UseShellExecute=true,Verb="runas",WorkingDirectory=Root};
        Directory.CreateDirectory(Local);
        WriteFile(Handoff,Json.Serialize(Current()));
        Process.Start(launch);Close();
    }
    void ContinuePlan(){
        var args=Environment.GetCommandLineArgs();
        if(args.Length>=3&&args[1]=="--reopen"&&File.Exists(Handoff)){
            var p=Json.Deserialize<Plan>(File.ReadAllText(Handoff));File.Delete(Handoff);
            Apply(p);
            autoRestart=Tech&&args.Contains("--restartSelected");
            Render((pages.ContainsKey(args[2])||Tech&&new[]{"cache","iso","copy","lab"}.Contains(args[2]))?args[2]:"home");
        }
        if(Tech&&args.Length==3&&args[1]=="--resume"){ResumeSetup(args[2]);return;}
        if(Tech&&args.Contains("--recheck")){
            var stateFile=Path.Combine(Local,"before-reboot.txt");
            if(File.Exists(stateFile)){
                lines.AddRange(File.ReadAllLines(stateFile));File.Delete(stateFile);
            }
            var checks=jobs.Where(j=>new[]{"rescan","pending","connect","info","checksecurity"}.Contains(j.Id)).ToArray();
            Start(checks,"install",false);
        }
    }
    string Describe(Job[] which){
        var result=new StringBuilder();
        foreach(var j in which){
            result.AppendLine("•  "+j.Name+(j.Disabled?"   [TẮT]":""));
            if((j.Id.StartsWith("canon:")||j.Id=="fix2900")&&!string.IsNullOrEmpty((string)opts["Inf"]))result.AppendLine("     INF dự phòng • "+opts["Inf"]);
            if(j.Id=="office"){
                var extra=jobs.Where(t=>t.Selected&&new[]{"outlook","access","onenote"}.Contains(t.Id)).Select(t=>t.Name);
                if((string)opts["Iso"]!="")result.AppendLine("     "+opts["Iso"]+"   ·   MSI dùng cấu hình của đĩa.");
                result.AppendLine("     Click-to-Run • "+opts["Year"]+" "+opts["Edition"]+" "+opts["Arch"]+"-bit "+opts["Language"]+"   "+string.Join(", ",extra));
            }
            if((j.Id=="esign"||j.Id=="itax"||j.Group=="fonts")&&opts[j.Id]!=null)result.AppendLine("     "+opts[j.Id]);
        }
        return result.ToString();
    }
    void Review(Job[] which)=>ShowText("Xem lại cấu hình",Describe(which));
    void Confirm(Job[] which,string mode){
        if(busy || which.Length==0)return;
        bool install=mode=="install";
        bool readOnly=which.All(j=>new[]{"scan","rescan","info","disk","battery","connect","license","pending","fontcheck","startup","checksecurity","trim"}.Contains(j.Id));
        bool personal=which.All(j=>j.Target!=null&&(bool)j.Target["User"]);
        if(install&&!Admin&&!readOnly&&!personal&&!which.All(j=>j==client)){
            if(Page=="uninstall"){
                if(Ask("Gỡ phần mềm toàn máy và tạo điểm khôi phục cần quyền quản trị. Mở lại WinKit và chọn lại ứng dụng sau khi nâng quyền?"))Elevate(true);
                return;
            }
            if(Ask("Windows cần quyền quản trị. Mở lại WinKit, kiểm tra lựa chọn và bấm chạy lần nữa. Nếu đã chọn tệp ngoài hoặc máy in, hãy chọn lại sau khi nâng quyền."))Elevate(true);
            return;
        }
        bool Has(string s)=>which.Any(j=>j.Id==s);
        if(which.Count(j=>new[]{"restore","restoreOn","restoreOff"}.Contains(j.Id))>1){Alert("Chỉ chọn một tác vụ System Restore trong một lượt.");return;}
        if(install&&which.Any(j=>new[]{"share","lan","map"}.Contains(j.Id))&&!Ask("Chỉ kết nối máy chủ nội bộ đáng tin cậy. Windows sẽ dùng tài khoản hiện tại. Kết nối tới "+opts["Share"]+"?"))return;
        if(Has("high")&&Has("balanced")||which.Count(j=>new[]{"wuon","wuoff","wumanual"}.Contains(j.Id))>1){Alert("Chỉ chọn một chế độ nguồn và một chế độ cập nhật.");return;}
        if(Has("office")&&mode!="install"&&(string)opts["Iso"]!=""){Alert("Vào Microsoft Office và chọn Dùng ODT trước khi tải kho.");return;}
        if(new[]{"online","setprinter","paper","testprint","queue"}.Any(Has)&&string.IsNullOrWhiteSpace((string)opts["Printer"])){Alert("Chọn máy in cụ thể trước khi thực hiện.");return;}
        if(new[]{"share","lan","map"}.Any(Has)&&!((string)opts["Share"]).StartsWith(@"\\")){Alert(@"Điền đường dẫn \\máy-chủ\tên-chia-sẻ đáng tin cậy.");return;}
        if(install&&Has("office")&&string.IsNullOrEmpty((string)opts["Iso"])&&((string)opts["Year"]=="2016"&&(string)opts["Edition"]=="Volume")){Alert("Office 2016 Volume cần ISO. Với bộ Retail hãy chọn Retail.");return;}
        string notice=install?"Các thay đổi sau áp dụng trực tiếp trên máy này.":"Chỉ tải bộ cài vào kho. Không cài trên máy.";
        if(Has("restoreOff"))notice+="\nTắt System Restore trên ổ Windows nếu chưa có điểm khôi phục. Máy sẽ không tạo được điểm mới cho đến khi bật lại.";
        if(Has("winpatch")||Has("wu")||Has("optional"))notice+="\nCó thể bật Windows Update và BITS ở chế độ Thủ công trên máy ngoài miền.";
        if(Has("wu")&&!Has("optional"))notice+="\nCài cả driver tùy chọn đã tải đủ trên máy. Bỏ qua BIOS và firmware.";
        if(Has("optional"))notice+="\nTự tải và cài cả driver tùy chọn từ Windows Update. Có thể thay driver hiện tại. Bỏ qua BIOS và firmware.";
        if(Has("setupManual"))notice+="\nKhi hết bản vá và driver phù hợp, Windows Update sẽ hỏi trước khi tải trên máy Pro trở lên không bị quản lý. Giữ USB đến khi bàn giao xong.";
        if(Tech&&install&&(Page=="home"||Page=="drivers"))notice+="\nGiữ USB để WinKit chạy tiếp sau khi khởi động lại và đăng nhập, tối đa 3 lần.";
        if(Has("client"))notice+="\nĐể lại HoTroHB.exe và lối tắt trên Desktop của "+Environment.UserName+".";
        if(Has("officePurge"))notice+="\nGỡ toàn bộ Office Click-to-Run, kể cả Project, Visio và mọi ngôn ngữ. Lưu tài liệu và đóng ứng dụng Office trước. Bộ MSI cũ cần gỡ riêng.";
        if(install&&Has("office"))notice+="\nXác nhận chạy đồng nghĩa với đồng ý điều khoản cấp phép Microsoft Office để cài tự động. Lưu tài liệu và đóng Office trước.";
        if(which.Any(j=>j.Target!=null))notice+="\nCó thể mất dữ liệu và cài đặt của ứng dụng. Đóng chương trình trước khi gỡ. Một số trình gỡ sẽ hỏi thêm.";
        if(which.Any(j=>j.Target?["Interactive"] is true))notice+="\nƯu tiên trình gỡ có giao diện. Hoàn tất các bước trong hộp thoại của ứng dụng.";
        if(which.Any(j=>j.Target?["Guided"] is true))notice+="\n360 Total Security cần xác nhận trực tiếp trong trình gỡ của hãng (Continue → Yes). Lưu tài liệu và khởi động lại sau khi gỡ.";
        if(Has("removePoint"))notice+="\nNếu không tạo được điểm khôi phục mới, WinKit sẽ dừng trước khi gỡ.";
        if(Has("setupUac"))notice+="\nTắt UAC cho toàn máy sau khi khởi động lại. Ứng dụng của quản trị viên có thể thay đổi hệ thống mà không cần hỏi. Chỉ xác nhận khi chủ máy đồng ý. Giữ nguyên BitLocker.";
        if(Has("queue"))notice+="\nHủy toàn bộ lệnh chờ của "+opts["Printer"]+".";
        if((Has("canon:2900")||Has("fix2900"))&&string.IsNullOrEmpty((string)opts["Inf"]))notice+="\nNếu cần, tải CAPT 3.30 x64 theo điều khoản Canon. Hãng chưa liệt kê Windows 11 trong danh sách hỗ trợ.";
        if(Has("wuoff"))notice+="\nTắt cập nhật tự động làm tăng nguy cơ bỏ sót bản vá.";
        if(Has("startupTrim"))notice+="\nTắt tự mở ứng dụng thông dụng, gồm cả mục dùng chung. OneDrive và Google Drive chỉ đồng bộ khi mở lại.";
        if(Has("backgroundOff"))notice+="\nChặn ứng dụng Windows chạy nền có thể làm chậm đồng bộ thư và tin nhắn.";
        if(Has("name"))notice+="\nTên hiển thị của "+Environment.UserName+" sẽ là Máy Tính HB.";
        if(Has("office")||which.Any(j=>j.Download||j.Id=="wu"||j.Id=="optional"||j.Group=="canon"))notice+="\nChỉ tiếp tục nếu có quyền cài và đồng ý điều khoản các gói được chọn.";
        bool restart=autoRestart&&Page=="home"&&install;
        if(restart)notice+="\nCó thể tự khởi động lại sau 60 giây. Lưu tài liệu trước.";
        if(Has("app:DucFabulous.UltraViewer")||Has("app:AnyDesk.AnyDesk"))notice+="\nCó ứng dụng điều khiển từ xa. Cần khách đồng ý.";
        if(Has("itax")||Has("esign"))notice+="\nChỉ chạy tệp ngoài từ nguồn đã xác minh.";
        var dialog=new Window{Title="Xác nhận • "+which.Length+" tác vụ",Owner=this,Width=600,Height=Math.Min(610,SystemParameters.WorkArea.Height-35),Background=B(wash),WindowStartupLocation=WindowStartupLocation.CenterOwner};
        var body=new DockPanel{Margin=new Thickness(20)};dialog.Content=body;
        var buttons=Add(body,Stack(true),Dock.Bottom);buttons.Margin=M(0,12);
        string startText=Has("restoreOff")?(Has("setupUac")?"Tắt UAC và System Restore":"Chạy và tắt System Restore"):Has("setupUac")?"Chạy và tắt UAC":which.Any(j=>j.Group=="uninstall")?"Xác nhận gỡ":install?"Xác nhận chạy":"Tải về kho";
        Add(buttons,Btn(startText,()=>dialog.DialogResult=true,"primary"));
        Add(buttons,Btn("Quay lại",()=>dialog.Close()));
        Add(buttons,Btn("Chạy thử không thay đổi",()=>{mode="preview";dialog.DialogResult=true;},"link"));
        Add(body,new ScrollViewer{Content=Box(Txt(notice,14,ink),pale,9,12),MaxHeight=dialog.Height*0.51,VerticalScrollBarVisibility=ScrollBarVisibility.Auto},Dock.Top).Margin=M(0,0,0,12);
        Add(body,new TextBox{Text=Describe(which),IsReadOnly=true,Padding=new Thickness(12),VerticalScrollBarVisibility=ScrollBarVisibility.Auto,TextWrapping=TextWrapping.Wrap,FontSize=14});
        if(dialog.ShowDialog()!=true)return;
        Start(which,mode,restart&&mode=="install",Tech&&Admin&&Page=="home"&&Has("setupUac")&&mode=="install");
    }
    void Note(string msg){
        var entry=DateTime.Now.ToString("HH:mm:ss")+"   "+msg.Trim();
        lines.Add(entry);
        if(Page=="log"&&logBox!=null){logBox.AppendText(entry+Environment.NewLine);logBox.ScrollToEnd();}
    }
    void Start(Job[] which,string mode,bool restart,bool confirmedSetup=false,int pass=0){
        if(Page!="log")previous=Page;
        running=which;finished=0;statuses.Clear();taskName="Chuẩn bị";lastMode=mode;allowRestart=restart;
        restartReady=false;control=Control();messages.ClearQueue();
        var req=Request(which,mode);
        if(which.Any(j=>j.Group=="uninstall")){
            var targets=new Hashtable();
            foreach(var j in which)if(j.Target!=null)targets.Add(j.Id,j.Target);
            req["Targets"]=targets;req["Admin"]=Admin;req["Removed"]=removedApps;
            req["InteractiveRemoval"]=which.Any(j=>j.Target?["Interactive"] is true);
        }
        req["ConfirmedSetup"]=confirmedSetup;
        req["ConfirmRestoreOff"]=mode=="install"&&Admin&&pass==0&&which.Any(j=>j.Id=="restoreOff");
        if(Tech&&Admin&&mode=="install"&&(confirmedSetup||pass>0||which.Any(j=>j.Id=="setupManual")||Page=="drivers"&&which.Any(j=>j.Id=="wu"||j.Id=="winpatch")))BeginResume(pass);
        busy=true;Render("log");
        Note("── "+DateTime.Now.ToString("dd/MM/yyyy")+" · "+(mode=="preview"?"CHẠY THỬ":mode=="install"?"THỰC HIỆN":"TẢI KHO")+" · "+running.Length+" tác vụ ──");
        var instance=control;
        timer=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(120)};
        timer.Tick+=(s,e)=>Consume();timer.Start();
        Task.Run(()=>{
            string err=null;
            try{err=RunEngine(req,instance,messages);}catch(Exception e){err=e.GetBaseException().Message;}
            Dispatcher.BeginInvoke(new Action(()=>Finish(err)));
        });
    }
    void Consume(){
        while(messages.TryDequeue(out var m)){
            int sep=m.IndexOf('|');if(sep<0)continue;
            string k=m.Substring(0,sep),value=m.Substring(sep+1);
            if(k=="log"){Note(value);continue;}
            var job=running.FirstOrDefault(j=>j.Id==value);
            if(job==null)continue;
            if(k=="start"){taskName=job.Name;Note("› "+taskName);}
            else{statuses[value]=k;finished++;Note((k=="done"?(lastMode=="preview"?"Chạy thử, chưa thực hiện · ":"✓ "):k=="warn"?"△ Cần kiểm tra · ":"✕ Lỗi · ")+job.Name);SaveResume();}
        }
        if(progress!=null){progress.Text=finished+" / "+running.Length+"    "+taskName;bar.Value=finished;}
    }
    void Finish(string error){
        timer.Stop();Consume();busy=false;
        bool stopped=(bool)control["Cancel"],restart=(bool)control["Restart"];
        if(!string.IsNullOrEmpty(error))Note("Lỗi phiên • "+error);
        int count=statuses.Values.Count(x=>x=="done");
        bool waiting=restart&&!stopped&&running.Any(j=>j.Id=="setupManual")&&!statuses.ContainsKey("setupManual");
        taskName=(stopped?"Đã dừng":waiting?"Chờ khởi động lại":lastMode=="preview"?"Kết thúc chạy thử":"Kết thúc")+"   ·   "+count+" xong   ·   "+(finished-count)+" cần xem lại"+(finished<running.Length?"   ·   "+(running.Length-finished)+" chưa chạy":"");
        if(lastMode=="preview"&&running.Any(j=>j.Group=="uninstall"))taskName="Chạy thử • chưa gỡ ứng dụng nào";
        Note(taskName);
        if(restart)Note("Cần khởi động lại.");
        restartReady=restart&&lastMode=="install";
        bool resumeReady=FinishResume(restartReady&&!stopped&&string.IsNullOrEmpty(error));
        Render("log");
        if(resumeReady&&allowRestart)Countdown();
    }
    void Countdown(){
        int seconds=60;
        var prompt=new Window{Title="Chuẩn bị khởi động lại",Owner=this,Width=468,Height=213,WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=B(wash),ResizeMode=ResizeMode.NoResize};
        var content=Stack();content.Margin=new Thickness(22);prompt.Content=content;
        var label=Add(content,Txt("Khởi động lại sau 60 giây",19,ink,true));
        Add(content,Txt("Lưu tài liệu. Giữ USB đến khi đăng nhập lại để quét thiết bị và kiểm tra trạng thái Windows.",13,grey)).Margin=M(0,8,0,14);
        var actions=Add(content,new WrapPanel());
        Add(actions,Btn("Khởi động lại ngay",()=>prompt.DialogResult=true,"primary"));
        Add(actions,Btn("Để sau",()=>prompt.Close()));
        var clock=new DispatcherTimer{Interval=TimeSpan.FromSeconds(1)};
        clock.Tick+=(s,e)=>{label.Text="Khởi động lại sau "+(--seconds)+" giây";if(seconds==0)prompt.DialogResult=true;};
        clock.Start();bool accepted=prompt.ShowDialog()==true;clock.Stop();
        if(!accepted){Note("Đã hủy khởi động lại.");return;}
        RestartNow();
    }
    void RestartNow(){
        if(busy||!restartReady)return;
        try{
            WriteFile(Path.Combine(Local,"before-reboot.txt"),LogText);
            Sys("shutdown.exe","/r /t 0");
        }catch(Exception e){Note(e.Message);}
    }
    void LogView(){
        var summary=Add(main,new DockPanel());
        if(!busy&&restartReady)Add(summary,Btn("Khởi động lại ngay",()=>{
            if(Ask("Hãy lưu tài liệu đang mở. Khởi động lại máy ngay bây giờ?","Khởi động lại Windows"))RestartNow();
        },"primary"),Dock.Right);
        progress=Add(summary,Txt(running.Length==0?"Chưa có tác vụ":finished+" / "+running.Length+"    "+taskName,16,ink,true));
        bar=Add(main,new ProgressBar{Minimum=0,Maximum=Math.Max(1,running.Length),Value=finished,Foreground=B(blue),Height=7,Margin=M(0,12,0,15)});
        logBox=Add(main,new TextBox{Text=LogText+(lines.Count>0?Environment.NewLine:""),IsReadOnly=true,TextWrapping=TextWrapping.Wrap,FontFamily=new System.Windows.Media.FontFamily("Segoe UI"),FontSize=14,Foreground=B(ink),Background=B(white),Padding=new Thickness(12),BorderBrush=B(line),VerticalScrollBarVisibility=ScrollBarVisibility.Auto,Height=Math.Max(310,(ActualHeight>0?ActualHeight:Height)-240)});
        logBox.Loaded+=(s,e)=>logBox.ScrollToEnd();
        if(busy)Add(footer,Btn("Dừng sau bước này",()=>{control["Cancel"]=true;Note("Đang chờ dừng an toàn…");},"primary"),Dock.Right);
        else{
            Add(footer,Btn("Trang chính",()=>Render("home"),"primary"),Dock.Right);
            if(running.Any(j=>j.Group=="uninstall"))Add(footer,Btn("Quét lại ứng dụng",()=>Render("uninstall"),"soft"),Dock.Right);
            if(removedApps.Count>0)Add(footer,Btn("Quét tệp sót",ReviewRemnants,"soft"),Dock.Right);
            if(running.Any(j=>j.Id=="officePurge")&&lastMode=="install"&&statuses.TryGetValue("officePurge",out var result)&&result=="done")
                Add(footer,Btn("Cài Office",()=>Render("office"),"soft"),Dock.Right);
            var retry=running.Where(j=>j.Group!="uninstall"&&j.Id!="setupUac"&&(!statuses.ContainsKey(j.Id)||statuses[j.Id]!="done")).ToArray();
            if(retry.Any(j=>j.Id=="setupManual"))retry=running.Where(j=>retry.Contains(j)||j.Group=="drivers"||j.Id=="pending").ToArray();
            if(retry.Length>0&&!(restartReady&&retry.Any(j=>j.Id=="setupManual")))Add(footer,Btn("Thử lại mục lỗi",()=>{if(lastMode=="preview")Start(retry,"preview",false);else Confirm(retry,lastMode);}),Dock.Right);
            if(previous!="home"&&previous!="uninstall")Add(footer,Btn("Quay lại",()=>Render(previous)),Dock.Right);
        }
        Add(footer,Btn("Xuất báo cáo",()=>{
            var f=new SaveFileDialog{FileName="HB-"+DateTime.Now.ToString("yyyyMMdd-HHmm")+".txt",Filter="Báo cáo|*.txt"};
            if(f.ShowDialog(this)==true)File.WriteAllText(f.FileName,"Máy Tính Cường HB  ·  0989 787 794  ·  sualaptopbacninh.com\r\n"+pc+"\r\n"+spec+"\r\n"+LogText,new UTF8Encoding(true));
        }));
    }
}
}
