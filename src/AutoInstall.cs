#if TECH
using System;
using System.Linq;
using System.IO;
using System.Collections;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace HB {
partial class MainWindow {
    bool pendingSetup;
    sealed class ApprovedMedia {
        public string Key,Layout,Receipt,BackupId,External,Partition,Drivers;
        public DateTime Created;
    }
    ApprovedMedia checkedMedia;
    bool DirectISO=>installMode!=2&&sourceISO.EndsWith(".iso",StringComparison.OrdinalIgnoreCase);
    string InstallKey=>media==null?"":string.Join("|",media.hash,media.images[selection].number,installMode,backup,storageInf);
    bool Scanned=>checkedMedia!=null&&checkedMedia.Key==InstallKey&&scanOK==InstallKey;
    static string Fingerprint(string path){
        using(var alg=System.Security.Cryptography.SHA256.Create())
        using(var f=File.OpenRead(path))return BitConverter.ToString(alg.ComputeHash(f)).Replace("-","");
    }
    static Hashtable Identify(DiskRow[] rows,string folder,string mode){
        Independent(folder,rows);
        var d=rows.Single(r=>r.parts.Any(p=>p.boot));
        var os=d.parts.Single(p=>p.boot);
        var letter=Path.GetPathRoot(folder).Substring(0,1);
        var ext=rows.Single(r=>r.parts.Any(p=>p.letter==letter));
        var vol=ext.parts.Single(p=>p.letter==letter);
        string identity=vol.id;
        if(ext.style=="MBR"&&!string.IsNullOrWhiteSpace(ext.serial)&&uint.TryParse(ext.signature,out var signature)&&signature!=0&&vol.offset>0&&vol.size>0)
            identity=string.Join("|","MBR",signature,ext.serial,vol.offset,vol.size);
        if(string.IsNullOrWhiteSpace(identity)||d.id==ext.id||!d.parts.Any(p=>p.efi)||string.IsNullOrWhiteSpace(os.id))
            throw new IOException("Cần ổ sao lưu độc lập có định danh rõ ràng và EFI cùng ổ Windows.");
        return new Hashtable(StringComparer.OrdinalIgnoreCase){
            {"Mode",mode},{"Target",d.id},{"External",ext.id},{"Part",os.id},{"Volume",identity},{"Drive",letter+":"}
        };
    }
    bool ConfirmMedia(bool final,bool clean,DiskRow d,Slice os,string target){
        var form=Stack();
        var w=new Window{Owner=this,Title=final?"Xác nhận cài đặt":"Đối chiếu ISO Microsoft",WindowStartupLocation=WindowStartupLocation.CenterOwner,Width=620,SizeToContent=SizeToContent.Height,MaxHeight=SystemParameters.WorkArea.Height,Background=B(white),ResizeMode=ResizeMode.NoResize,Content=new ScrollViewer{Content=form,VerticalScrollBarVisibility=ScrollBarVisibility.Auto}};
        form.Margin=new Thickness(22);
        Add(form,Txt((clean?"Cài sạch  •  ":"Giữ ứng dụng và dữ liệu  •  ")+media.images[selection].name,19,ink,true));
        Add(form,Txt(sourceISO+"\nỔ "+d.number+"   "+d.name+"   /   P"+os.number+"   /   "+os.letter+":   /   "+Capacity(os.size)+"\nBản sao   "+backup,14,grey)).Margin=M(0,12,0,10);
        Add(form,Txt(clean?"Cài sạch sẽ loại bỏ ứng dụng và dữ liệu trên phân vùng Windows. Các thư mục chưa chọn không nằm trong bản sao tệp.":"Windows Setup chỉ được phép chạy ở chế độ giữ ứng dụng và dữ liệu.",14,ink,true));
        if(!final&&clean)Add(form,Txt("Sau khi quét đạt, công cụ sẽ tạo ảnh hệ thống trong "+target+@"\WindowsImageBackup. Ảnh có dữ liệu riêng tư của khách. Giữ ổ sao lưu an toàn.",13,grey)).Margin=M(0,8);
        if(final&&clean)Add(form,Txt("Đã kiểm tra ảnh hệ thống. Đây chưa phải phép thử phục hồi toàn máy. Không dùng bản thử trên máy khách chưa có phương án cứu hộ.",13,grey)).Margin=M(0,8);
        var expected=final?(clean?"CAI SACH ":"GIU ")+os.letter+": "+Path.GetFileName(backup):media.hash;
        Add(form,Txt(final?"Nhập chính xác   "+expected:"Dán SHA-256 lấy độc lập từ nguồn Microsoft của ISO này",13,blue,true)).Margin=M(0,16,0,6);
        var field=Add(form,Field("",final?"Mã xác nhận":"64 ký tự SHA-256",540));
        var check=Add(form,Check(final?"Đã thử mở dữ liệu phục hồi, đóng ứng dụng và có quyền cài lại":"Tôi có quyền và đồng ý điều khoản cấp phép của Microsoft",false,v=>{}));
        check.Margin=M(0,12,0,12);
        var row=Add(form,Stack(true));
        var cancel=Add(row,Btn("Hủy",()=>w.DialogResult=false));cancel.IsCancel=true;
        var yes=Add(row,Btn(final?"Bắt đầu cài đặt":clean?"Quét và tạo ảnh hệ thống":"Quét tương thích",()=>w.DialogResult=true,"primary"));
        void Validate(){yes.IsEnabled=check.IsChecked==true&&field.Text.Trim().Equals(expected,StringComparison.OrdinalIgnoreCase);}
        field.TextChanged+=(s,e)=>Validate();check.Click+=(s,e)=>Validate();Validate();
        return w.ShowDialog()==true;
    }
    void SetupFooter(){
        if(pendingSetup){
            main.IsEnabled=false;
            StudioFoot("Windows Setup đã chuẩn bị xong. Lưu công việc rồi khởi động lại để tiếp tục cài đặt.","Khởi động lại ngay",()=>{
                if(Ask("Khởi động lại máy để Windows Setup tiếp tục cài đặt?"))Sys("shutdown.exe","/r /t 0");
            });
            main.IsEnabled=false;
            return;
        }
        string note=installMode==2?"SSD mới • Chỉ cài từ ISO khi toàn bộ ổ trống. Không đổi thứ tự boot.":installMode==0?"Cài sạch cần bản sao tệp mới và ảnh hệ thống trên ổ vật lý khác.":"Chỉ cài khi giữ được cả ứng dụng và dữ liệu.";
        string caption=media==null?"Chọn bộ cài":backup==""&&installMode!=2?"Sao lưu trước":installMode==2&&HasIso?"Cài lên SSD mới":DirectISO?(Scanned?"Duyệt cài Windows":installMode==0?"Quét và sao lưu hệ thống":"Quét tương thích"):"Xuất bộ cài WIM";
        StudioFoot(studioNote==""?note:studioNote,caption,()=>{
            if(media==null){ChooseISO();return;}
            if(backup==""&&installMode!=2){Render("copy");return;}
            if(installMode==2&&HasIso){BeginSSD();return;}
            if(!DirectISO){Proceed();return;}
            BeginISO();
        });
    }
    string DriverFingerprint(){
        if(storageInf=="")return "";
        Transfer.SafeFolder(Path.GetDirectoryName(storageInf));
        return string.Join("|",Directory.EnumerateFiles(Path.GetDirectoryName(storageInf)).OrderBy(s=>s).Select(f=>{
            Transfer.SafeFolder(f);return Path.GetFileName(f)+":"+Fingerprint(f);
        }));
    }
    void BeginISO(){
        if(!Admin||working||busy||pendingSetup||!DirectISO)return;
        if(disks.Length==0){RefreshDisks();return;}
        if(!freshSources.TryGetValue(backup,out var lastSources)||!lastSources.Any(p=>string.Equals(Path.GetPathRoot(p),Path.GetPathRoot(Environment.SystemDirectory),StringComparison.OrdinalIgnoreCase))){
            Alert("Hãy chép dữ liệu từ ổ Windows trong phiên này và chọn Kiểm tra để cài Windows. Không dùng bản sao cũ để tự động cài.");return;
        }
        bool final=Scanned,clean=installMode==0;
        var mode=clean?"Clean":"Upgrade";
        var guard=Identify(disks,backup,mode);
        var disk=disks.Single(d=>d.parts.Any(p=>p.boot));
        var os=disk.parts.Single(p=>p.boot);
        if(clean&&!final){
            var storage=disks.SelectMany(x=>x.parts).Single(p=>p.letter+":"==(string)guard["Drive"]);
            if(storage.free.HasValue&&os.free.HasValue){
                long needed=os.size-os.free.Value+10L*1073741824;
                if(storage.free.Value<needed){
                    Alert("Ổ sao lưu còn "+Capacity(storage.free.Value)+". Cần khoảng "+Capacity(needed)+" cho ảnh hệ thống. Chọn ổ vật lý khác còn đủ chỗ.");return;
                }
            }
        }
        if(!ConfirmMedia(final,clean,disk,os,(string)guard["Drive"]))return;
        string key=InstallKey,iso=sourceISO,sha=media.hash,folder=backup;
        int index=media.images[selection].number;
        var approved=checkedMedia;
        var reviewed=disks;
        scanOK="";checkedMedia=null;
        guard["Hash"]=sha;guard["License"]=true;guard["Driver"]=storageInf;
        Perform(final?"Kiểm tra lại ISO, ảnh hệ thống và tệp nguồn…":"Đang kiểm tra dữ liệu và quét tương thích Windows Setup…",async()=>{
            void Report(string msg){statusText.Text=msg;Note(msg);}
            var state=final?approved:await Task.Run(()=>new ApprovedMedia{Key=key,Drivers=DriverFingerprint(),Layout=TargetPlan(reviewed),External=(string)guard["External"],Partition=(string)guard["Volume"],BackupId=Fingerprint(Path.Combine(folder,"HB.json"))});
            Action verify=()=>{
                var live=ReadDisks();
                var pair=Identify(live,folder,mode);
                if(state.Key!=key||state.Drivers!=DriverFingerprint()||TargetPlan(live)!=state.Layout||state.External!=(string)pair["External"]||state.Partition!=(string)pair["Volume"]||state.BackupId!=Fingerprint(Path.Combine(folder,"HB.json")))
                    throw new IOException("Máy, bản sao hoặc bố cục ổ đã thay đổi. Dừng cài.");
                CheckCopy(folder);
            };
            await Task.Run(verify);
            if(!final){
                var code=await Task.Run(()=>MediaAction("scan",iso,sha,index,"",guard));
                if(code!="C1900210")throw new IOException("Windows Setup chưa xác nhận tương thích.");
                if(clean){
                    Report("Đang tạo ảnh hệ thống và kiểm tra lại VHDX trên "+guard["Drive"]+" …");
                    state.Receipt=await Task.Run(()=>MediaAction("recovery","","",0,"",guard));
                    if(string.IsNullOrWhiteSpace(state.Receipt))throw new IOException("Thiếu xác nhận ảnh hệ thống.");
                    await Task.Run(verify);
                }
                state.Created=DateTime.UtcNow;
                checkedMedia=state;scanOK=key;
                return clean?"Đã kiểm tra bản sao và ảnh hệ thống. Thử phục hồi dữ liệu trước khi duyệt.":"Đã qua kiểm tra tương thích. Chỉ cho phép giữ ứng dụng và dữ liệu.";
            }
            if(DateTime.UtcNow-state.Created>TimeSpan.FromHours(2))throw new IOException("Kết quả quét quá 2 giờ. Cần kiểm tra lại.");
            guard["Approved"]=true;guard["Scanned"]="C1900210";guard["Receipt"]=state.Receipt;
            guard["Recheck"]=verify;
            Report("Đang đọc lại bản sao và chạy Windows Setup. Không tắt máy hoặc tháo ổ.");
            var result=await Task.Run(()=>MediaAction("stage",iso,sha,index,"",guard));
            if(result!="00000000")throw new IOException("Windows Setup chưa chuẩn bị xong.");
            pendingSetup=true;
            return "Chờ khởi động lại để tiếp tục cài đặt.";
        });
    }
}
}
#endif
