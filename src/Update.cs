using System;
using System.IO;
using System.Reflection;
using System.Text;
using System.Net;
using System.Security.Cryptography;
using System.Threading.Tasks;
using System.Windows;
using System.Diagnostics;
using System.Linq;
namespace HB {
partial class MainWindow {
    const string Feed="https://github.com/duongfixlap-png/WinKitHB/releases/";
    static string Channel=>Tech?"WinKitHB":"HoTroHB";
    static Version CurrentVersion=>Assembly.GetExecutingAssembly().GetName().Version;
    bool checking,interacted;
    byte[] pendingImage;
    Version pendingVersion;
    static byte[] DownloadRelease(string file,int limit){
        var req=(HttpWebRequest)WebRequest.Create(Feed+file);
        req.UserAgent="WinKitHB-Update/"+CurrentVersion;
        req.Timeout=9500;req.ReadWriteTimeout=12000;req.MaximumAutomaticRedirections=4;
        using(var res=(HttpWebResponse)req.GetResponse()){
            var url=res.ResponseUri;
            if(url.Scheme!="https"||!(url.Host=="github.com"||url.Host.EndsWith(".githubusercontent.com",StringComparison.OrdinalIgnoreCase)))throw new InvalidDataException("Nguồn cập nhật không hợp lệ.");
            if(res.ContentLength>limit)throw new InvalidDataException("Tệp cập nhật quá lớn.");
            using(var input=res.GetResponseStream())using(var output=new MemoryStream()){
                var buf=new byte[32768];int n;
                while((n=input.Read(buf,0,buf.Length))>0){
                    if(output.Length+n>limit)throw new InvalidDataException("Vượt giới hạn kích thước.");
                    output.Write(buf,0,n);
                }
                return output.ToArray();
            }
        }
    }
    static byte[] VerifyUpdate(byte[] envelope,string expected,Version version){
        using(var rsa=new RSACryptoServiceProvider()){
            rsa.PersistKeyInCsp=false;
            rsa.FromXmlString(Read("publisher.xml"));
            int prefix=rsa.KeySize/8;
            if(envelope.Length<=prefix)throw new InvalidDataException("Thiếu chữ ký.");
            var signature=envelope.Take(prefix).ToArray();
            var payload=envelope.Skip(prefix).ToArray();
            if(!rsa.VerifyData(payload,CryptoConfig.MapNameToOID("SHA256"),signature))throw new InvalidDataException("Chữ ký cập nhật không khớp.");
            string header="WinKitHB1|"+expected+"|"+version+"|";
            if(payload.Length<header.Length+2||Encoding.ASCII.GetString(payload,0,header.Length)!=header||payload[header.Length]!=77||payload[header.Length+1]!=90)
                throw new InvalidDataException("Sai phiên bản hoặc sai loại ứng dụng.");
            return payload.Skip(header.Length).ToArray();
        }
    }
    static Version Latest(){
        var bucket=Guid.NewGuid().ToString("N");
        var value=Encoding.ASCII.GetString(DownloadRelease("latest/download/version.txt?check="+bucket,80)).Trim();
        if(!Version.TryParse(value,out Version version)||version.Revision<0)throw new InvalidDataException("Thông tin phiên bản không hợp lệ.");
        return version;
    }
    static void ReplaceVerified(string target,byte[] exe,Version v,Action after){
        string stem=target+"."+Guid.NewGuid().ToString("N");
        string tmp=stem+".new",old=stem+".previous";
        try{
            using(var f=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){f.Write(exe,0,exe.Length);f.Flush(true);}
            var id=AssemblyName.GetAssemblyName(tmp);
            if(id.Version!=v||id.Name!=Channel)throw new InvalidDataException("Sai phiên bản hoặc loại tệp.");
            if(target==Exe&&AssemblyName.GetAssemblyName(target).Version!=CurrentVersion)throw new IOException("Tệp đã thay đổi. Hãy mở lại WinKit.");
            File.Move(target,old);
            bool installed=false;
            try{File.Move(tmp,target);installed=true;after();}
            catch{if(installed)File.Move(target,tmp);if(!File.Exists(target))File.Move(old,target);throw;}
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    static void CleanBackups(string target,Version current){
        string prefix=Path.GetFileName(target)+".";
        const string suffix=".previous";
        foreach(string file in Directory.EnumerateFiles(Path.GetDirectoryName(target),prefix+"*"+suffix)){
            string name=Path.GetFileName(file);
            if(name.Length!=prefix.Length+32+suffix.Length||!name.StartsWith(prefix,StringComparison.OrdinalIgnoreCase)||
                !name.EndsWith(suffix,StringComparison.OrdinalIgnoreCase)||!Guid.TryParseExact(name.Substring(prefix.Length,32),"N",out _))continue;
            try{
                var id=AssemblyName.GetAssemblyName(file);
                if(id.Name==Channel&&id.Version<current)File.Delete(file);
            }catch(IOException){}catch(UnauthorizedAccessException){}catch(BadImageFormatException){}
        }
    }
    async void CheckUpdate(bool manual){
        if(checking||busy)return;
        checking=true;
        try{
            if(manual)Title="Đang kiểm tra cập nhật…";
            var next=await Task.Run(()=>Latest());
            if(next<=CurrentVersion){if(manual)Alert("Đã dùng bản mới nhất "+CurrentVersion+".");return;}
            var image=await Task.Run(()=>VerifyUpdate(DownloadRelease("download/v"+next+"/"+Channel+".hbupdate",16777216),Channel,next));
            if(!IsVisible)return;
            if(busy||!IsEnabled||(!manual&&interacted)){
                pendingImage=image;pendingVersion=next;
                Title=WindowTitle+"  •  Sẽ cập nhật lên "+next+" khi đóng";
                Note("Đã kiểm tra chữ ký bản "+next+". WinKit sẽ cập nhật khi đóng ứng dụng.");
                return;
            }
            if(manual&&!Ask("Cập nhật lên "+next+" và mở lại WinKit?"))return;
            ReplaceVerified(Exe,image,next,()=>Process.Start(new ProcessStartInfo(Exe,"--updated"){UseShellExecute=true,WorkingDirectory=Root}));
            pendingImage=null;Close();
        }catch(Exception ex){
            Note("Cập nhật • "+ex.Message);
            if(!manual)Title=WindowTitle+"  •  Chưa cập nhật được, xem Nhật ký";
            if(manual)Alert("Giữ nguyên bản hiện tại. "+ex.Message);
        }finally{checking=false;if(manual)Title=WindowTitle;}
    }
    string WindowTitle=>"Máy Tính Cường HB  •  "+(Tech?"WinKit kỹ thuật viên":"Hỗ trợ máy tính")+"  "+CurrentVersion;
    async void Startup(){
        var arg=Environment.GetCommandLineArgs();
        Closed+=(s,e)=>{
            if(pendingImage==null)return;
            try{ReplaceVerified(Exe,pendingImage,pendingVersion,()=>{});}
            catch(Exception ex){MessageBox.Show("Chưa cập nhật được WinKit. "+ex.Message,"Máy Tính Cường HB");}
        };
        ContinuePlan();
        if(arg.Length==1)CheckUpdate(false);
        await Task.Delay(2500);
        try{await Task.Run(()=>CleanBackups(Exe,CurrentVersion));}
        catch(Exception e){Note("Bản dự phòng • "+e.Message);}
    }
    static void TestUpdate(bool network){
        var version=network?Latest():CurrentVersion;
        byte[] data=network?DownloadRelease("download/v"+version+"/"+Channel+".hbupdate",16777216):File.ReadAllBytes(Path.Combine(Root,Channel+".hbupdate"));
        var exe=VerifyUpdate(data,Channel,version);
        if(!exe.SequenceEqual(File.ReadAllBytes(Exe)))throw new Exception("Khác nội dung bản phát hành.");
        try{VerifyUpdate(data,Tech?"HoTroHB":"WinKitHB",version);throw new Exception("Nhầm kênh");}catch(InvalidDataException){}
        data[data.Length-1]^=1;
        try{VerifyUpdate(data,Channel,version);throw new Exception("Sai chữ ký");}catch(InvalidDataException){}
        string dir=Path.Combine(Path.GetTempPath(),"HB-Check-"+Guid.NewGuid().ToString("N"));Directory.CreateDirectory(dir);
        string target=Path.Combine(dir,"maytinhHB.exe");
        try{
            File.WriteAllText(target+".previous","legacy");
            File.WriteAllText(target,"previous");
            try{ReplaceVerified(target,exe,version,()=>{throw new InvalidOperationException();});}catch(InvalidOperationException){}
            if(File.ReadAllText(target)!="previous")throw new Exception("Rollback failed");
            ReplaceVerified(target,exe,version,()=>{});
            if(!File.ReadAllBytes(target).SequenceEqual(exe))throw new Exception("Update failed");
            ReplaceVerified(target,exe,version,()=>{});
            CleanBackups(target,new Version(version.Major,version.Minor,version.Build,version.Revision+1));
            if(File.ReadAllText(target+".previous")!="legacy"||Directory.GetFiles(dir).Length!=3)throw new Exception("Backup isolation failed");
        }finally{
            foreach(var f in Directory.GetFiles(dir))File.Delete(f);
            for(int i=0;;i++){
                try{Directory.Delete(dir);break;}
                catch(IOException)when(i<20){System.Threading.Thread.Sleep(100);}
            }
        }
    }
}
}
