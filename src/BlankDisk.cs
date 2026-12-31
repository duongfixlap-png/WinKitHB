#if TECH
using System;
using System.IO;
using System.Linq;
using System.Collections;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;
using System.Windows;
using System.Windows.Controls;

namespace HB {
partial class MainWindow {
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,EntryPoint="CreateFileW")]
    static extern SafeFileHandle OpenDiskRead(string path,uint access,uint share,IntPtr security,uint create,uint flags,IntPtr template);
    [DllImport("msvcrt.dll",CallingConvention=CallingConvention.Cdecl)]
    static extern int memcmp(byte[] a,byte[] b,UIntPtr count);
    static bool CheckBlank(Stream stream,long size,Action<long> report){
        var buffer=new byte[4*1024*1024];
        var zeros=new byte[buffer.Length];
        if(size<=0)return false;
        long done=0;
        while(done<size){
            int request=(int)Math.Min(buffer.Length,size-done);
            int n=stream.Read(buffer,0,request);
            if(n!=request||memcmp(buffer,zeros,(UIntPtr)n)!=0)return false;
            done+=n;
            if(done==size||done%(1024L*1024*1024)==0)report(done);
        }
        return true;
    }
    static bool BlankDevice(string path,long size,Action<long> report){
        if(!path.StartsWith(@"\\?\",StringComparison.Ordinal)||!path.EndsWith("#{53f56307-b6bf-11d0-94f2-00a0c91efb8b}",StringComparison.OrdinalIgnoreCase))
            throw new IOException("Không nhận diện được đường dẫn ổ vật lý.");
        using(var h=OpenDiskRead(path,0x80000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
            if(h.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());
            using(var s=new FileStream(h,FileAccess.Read,4096,false))return CheckBlank(s,size,report);
        }
    }
    bool HasIso=>media!=null&&sourceISO.EndsWith(".iso",StringComparison.OrdinalIgnoreCase);
    void BeginSSD(){
        if(!Admin||working||busy||pendingSetup||installMode!=2||!HasIso)return;
        var d=disks.SingleOrDefault(x=>Candidate(x)&&x.id==rawId);
        if(d==null||string.IsNullOrEmpty(d.devicePath)){Alert("Chọn SSD mới có mã ổ duy nhất. Quét lại nếu vừa kết nối.");return;}
        var edition=media.images[selection];
        var form=Stack();
        var w=new Window{Owner=this,Title="Xác nhận SSD mới • UEFI",Width=630,SizeToContent=SizeToContent.Height,WindowStartupLocation=WindowStartupLocation.CenterOwner,Content=form,Background=B(white)};
        form.Margin=new Thickness(24);
        Add(form,Txt(edition.name+"   →   Ổ "+d.number+"   "+d.name,18,ink,true));
        Add(form,Txt("Dung lượng "+Capacity(d.size)+"   •   Serial "+d.serial,14,blue,true)).Margin=M(0,10,0,12);
        Add(form,Txt("Tạo GPT, EFI, MSR, Windows và Recovery sau khi đọc toàn bộ ổ. Nếu thấy bất kỳ byte khác 0, WinKit dừng. Không dùng cho ổ cần cứu dữ liệu. Cắm sạc và không tháo ổ.",14,ink));
        Add(form,Txt("SHA-256 độc lập từ Microsoft",13,grey)).Margin=M(0,15);
        var sha=Add(form,Field("","SHA-256",540));
        string confirm="SSD "+d.serial.Trim();
        Add(form,Txt("Nhập chính xác   "+confirm,13,grey)).Margin=M(0,10);
        var typed=Add(form,Field("","Xác nhận ổ mới",540));
        var row=Add(form,Stack(true));row.Margin=M(0,16);
        Add(row,Btn("Hủy",()=>w.DialogResult=false)).IsCancel=true;
        var go=Add(row,Btn("Kiểm tra toàn ổ và cài đặt",()=>w.DialogResult=true,"primary"));
        go.IsEnabled=false;
        TextChangedEventHandler change=(s,e)=>go.IsEnabled=typed.Text.Trim()==confirm&&sha.Text.Trim().Equals(media.hash,StringComparison.OrdinalIgnoreCase);
        sha.TextChanged+=change;typed.TextChanged+=change;
        if(w.ShowDialog()!=true)return;
        var iso=sourceISO;var hash=media.hash;
        Perform("Đang kiểm tra nguồn ISO và SSD mới…",async()=>{
            var progress=new Progress<string>(s=>{if(working)statusText.Text=s;});
            Func<string,long,bool> read=(path,size)=>{
                if(size!=d.size||path!=d.devicePath)return false;
                return BlankDevice(path,size,n=>((IProgress<string>)progress).Report(n==size?"Đang tạo phân vùng và bung Windows…":"Đang kiểm tra SSD "+Capacity(n)+" / "+Capacity(size)));
            };
            var guard=new Hashtable(StringComparer.OrdinalIgnoreCase){
                {"Approved",true},{"RecoveryScript",Read("FinishPE.cmd")},{"Hash",hash},{"BlankCheck",read},{"Driver",storageInf},{"Id",d.id},{"Serial",d.serial},{"Bytes",d.size},{"Path",d.devicePath}
            };
            try{
                var result=await Task.Run(()=>MediaAction("newssd",iso,hash,edition.number,"",guard));
                if(result!="SSD_READY")throw new IOException("Chưa xác minh được SSD sau triển khai.");
                return "Đã ghi Windows, EFI và WinRE. Tắt máy, tách ổ cũ và thử khởi động SSD mới độc lập.";
            }finally{rawId="";disks=await Task.Run(ReadDisks);}
        });
    }
}
}
#endif
