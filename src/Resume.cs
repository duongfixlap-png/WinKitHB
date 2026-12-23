using System;
using System.IO;
using System.Linq;
using System.Diagnostics;
using System.Security.Principal;
using Microsoft.Win32;
namespace HB {
internal class SetupProgress {
    public string Id{get;set;}
    public string FileName{get;set;}
    public long Expiry{get;set;}
    public int Pass{get;set;}
    public bool Restart{get;set;}
    public Plan Plan{get;set;}
    public string[] Remaining{get;set;}
    public string[] Paths{get;set;}
}
partial class MainWindow {
    const string RunOncePath=@"Software\Microsoft\Windows\CurrentVersion\RunOnce";
    const string ResumeName="WinKitHB-Resume";
    const string StatePath=@"SOFTWARE\MayTinhCuongHB\Setup";
    static string StateName=>WindowsIdentity.GetCurrent().User.Value;
    static readonly string[] savedPaths={"Iso","Inf","vni","abc","fontcustom","esign","itax"};
    SetupProgress session;
    string RebootLog=>Path.Combine(Local,"before-reboot.txt");
    string[] RemainingJobs(){
        var scans=new[]{"winpatch","wu","optional","rescan","pending","checksecurity","connect","info","cleanPins","compactTray","diagnosticMin"};
        return running.Where(j=>j.Id!="setupUac"&&j.Id!="restoreOff"&&(scans.Contains(j.Id)||!statuses.TryGetValue(j.Id,out string status)||status=="fail"||status=="warn"&&(j.Download||j.Group=="canon"||j.Id=="setupManual"||j.Id=="scan")))
            .Select(j=>j.Id).Distinct().ToArray();
    }
    void BeginResume(int pass){
        if(pass>=3){Note("Đã đủ 3 lần chạy tiếp. Kiểm tra cập nhật còn lại trong Windows.");return;}
        try{
            session=new SetupProgress{Id=Guid.NewGuid().ToString("N"),FileName=Exe,Expiry=DateTime.UtcNow.AddHours(24).Ticks,Pass=pass+1,
                Restart=allowRestart,Plan=Current(),Paths=savedPaths.Select(k=>opts[k] as string??"").ToArray()};
            SaveResume();
            if(session==null)return;
            using(var key=Registry.CurrentUser.CreateSubKey(RunOncePath)){
                key.SetValue(ResumeName,"\""+Exe+"\" --resume "+session.Id);
            }
            Note("Đã bật chạy tiếp khi đăng nhập lại. Giữ USB và dùng cùng tài khoản Windows.");
        }catch(Exception ex){Note("Không tạo được lịch chạy tiếp • "+ex.Message);ClearResume();}
    }
    void SaveResume(){
        if(session==null)return;
        try{
            session.Remaining=RemainingJobs();
            using(var key=Registry.LocalMachine.CreateSubKey(StatePath)){
                key.SetValue(StateName,Json.Serialize(session),RegistryValueKind.String);
            }
        }catch(Exception e){Note("Không lưu được tiến độ • "+e.Message);ClearResume();}
    }
    void ClearResume(){
        session=null;
        try{
            using(var key=Registry.CurrentUser.OpenSubKey(RunOncePath,true))key?.DeleteValue(ResumeName,false);
            using(var key=Registry.LocalMachine.OpenSubKey(StatePath,true))key?.DeleteValue(StateName,false);
        }catch(Exception e){Note("Không xóa được lịch chạy tiếp • "+e.Message);}
    }
    bool FinishResume(bool shouldRestart){
        if(session==null)return false;
        if(!shouldRestart){ClearResume();return false;}
        SaveResume();
        if(session==null)return false;
        Note("Sẽ kiểm tra và chạy tiếp "+session.Remaining.Length+" tác vụ sau khi đăng nhập lại.");
        try{WriteFile(RebootLog,LogText);}catch(Exception e){Note(e.Message);}
        session=null;
        return true;
    }
    void ResumeSetup(string token){
        try{
            if(!Guid.TryParseExact(token,"N",out _))return;
            var raw=Registry.GetValue(@"HKEY_LOCAL_MACHINE\"+StatePath,StateName,null) as string;
            if(string.IsNullOrEmpty(raw))return;
            var saved=Json.Deserialize<SetupProgress>(raw);
            if(saved.Id!=token||saved.Pass<1||saved.Pass>3||saved.FileName!=Exe||saved.Expiry<DateTime.UtcNow.Ticks){
                Alert("Phiên cài đặt đã hết hạn hoặc vị trí WinKit đã thay đổi.");return;
            }
            if(!Admin){
                Process.Start(new ProcessStartInfo(Exe,"--resume "+token){UseShellExecute=true,Verb="runas",WorkingDirectory=Root});
                Close();return;
            }
            ClearResume();
            Apply(saved.Plan);
            for(int i=0;i<savedPaths.Length;i++)opts[savedPaths[i]]=saved.Paths[i];
            var todo=saved.Remaining.Select(id=>jobs.FirstOrDefault(j=>j.Id==id)).Where(j=>j!=null).ToArray();
            if(File.Exists(RebootLog)){lines.AddRange(File.ReadAllLines(RebootLog));File.Delete(RebootLog);}
            if(todo.Length==0){Note("Không còn tác vụ cần chạy tiếp.");Render("log");return;}
            Note("Tiếp tục sau khởi động lại • lần "+saved.Pass+" / 3");
            Start(todo,"install",saved.Restart,false,saved.Pass);
        }catch(Exception e){Alert("Chưa thể tiếp tục Setup. "+e.Message);}
    }
}
}
