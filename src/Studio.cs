#if TECH
using System;
using System.IO;
using System.Linq;
using Microsoft.Win32;
using System.Collections.Generic;
using System.Management.Automation;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Web.Script.Serialization;
namespace HB {
partial class MainWindow {
    class DiskRow { public string signature{get;set;}  public string devicePath{get;set;} public int number{get;set;} public string name{get;set;} public string style{get;set;} public string bus{get;set;} public string id{get;set;} public string serial{get;set;} public long size{get;set;} public Slice[] parts{get;set;} }
    class Slice { public string encryption{get;set;}  public int number{get;set;} public string label{get;set;} public string id{get;set;} public string letter{get;set;} public string kind{get;set;} public long offset{get;set;} public long size{get;set;} public long? free{get;set;} public bool boot{get;set;} public bool efi{get;set;} }
    class MediaSet {public string hash{get;set;} public Edition[] images{get;set;} }
    class Edition { public int number{get;set;} public string name{get;set;} public long size{get;set;} public override string ToString()=>number+"    "+name+"    ·    "+Capacity(size); }
    static string Capacity(long n)=>n<1073741824?Math.Round(n/1048576d)+" MB":(n/1073741824d).ToString("0.#")+" GB";
    DiskRow[] disks=new DiskRow[0];
    MediaSet media;
    int selection,installMode;
    string rawId="",storageInf="";
    static bool Candidate(DiskRow d)=>d.style=="RAW"&&d.parts.Length==0&&!string.IsNullOrWhiteSpace(d.id)&&!string.IsNullOrWhiteSpace(d.serial)&&(d.bus=="NVMe"||d.bus=="SATA");
    string sourceISO="",scanOK="",studioNote="",backup="",workFolder="",health="";
    bool working;
    CancellationTokenSource stopCopy;
    TextBlock statusText;
    readonly List<string> inputs=new List<string>();
    string destination="",transferNote="",lastCopy="";
    bool restoring;
    readonly Dictionary<string,string[]> freshSources=new Dictionary<string,string[]>(StringComparer.OrdinalIgnoreCase);
    void CheckCopy(string dir){
        Independent(dir,ReadDisks());
        var t=new Transfer(CancellationToken.None,null);
        var r=t.Verify(dir);
        t.TrialRestore(dir,r);
        if(freshSources.TryGetValue(dir,out var sources))t.CompareSources(r,sources);
    }
    string TypedPath(string title){
        var input=Field("",title,450);
        var content=Stack();
        var dialog=new Window{Title=title,Owner=this,Content=content,WindowStartupLocation=WindowStartupLocation.CenterOwner,SizeToContent=SizeToContent.WidthAndHeight,ResizeMode=ResizeMode.NoResize,Background=B(white)};
        content.Margin=new Thickness(18);
        Add(content,Txt(@"Đường dẫn thư mục hoặc \\máy-chủ\thư-mục",14,ink,true));
        Add(content,input).Margin=M(0,10,0,10);
        var ok=Add(content,Btn("Chọn",()=>{dialog.DialogResult=true;},"primary"));ok.IsDefault=true;
        dialog.Loaded+=(s,e)=>input.Focus();
        if(dialog.ShowDialog()!=true)return null;
        string path=input.Text.Trim().Trim('"');
        if(!Path.IsPathRooted(path)||!Directory.Exists(path))throw new IOException("Không mở được thư mục.");
        return Path.GetFullPath(path);
    }
    readonly Dictionary<string,int> labResults=new Dictionary<string,int>();
    void StudioColors(){
        blue=dark?"#58E3C5":"#006F67";pale=dark?"#123631":"#DCF6EF";
        if(!dark)return;
        white="#131D29";wash="#0B121D";line="#293847";ink="#F1F6FC";grey="#A3B4C9";
    }
    void StudioStart(){
        dark=true;StudioColors();Title="WinKit HB Studio   /   2.0   •   Bản thử nghiệm kỹ thuật viên";
        Render("iso");
        Loaded+=(s,e)=>{if(Environment.GetCommandLineArgs().Length==1)RefreshDisks();};
        Closing+=(s,e)=>{if(working){e.Cancel=true;Alert("Đợi tác vụ kết thúc trước khi đóng.");}};
    }
    Border StudioNav(){
        var nav=new DockPanel();
        var logo=Add(nav,Stack(true));logo.Margin=M(0,0,18);
        var hb=Add(logo,Txt("HB",24,blue,true));hb.FontStyle=FontStyles.Italic;
        Add(logo,Txt("   WinKit",18,ink,true));Add(logo,Txt("  2.0",13,blue,true));
        var tabs=Add(nav,new WrapPanel());tabs.IsEnabled=!busy&&!working&&!pendingSetup;
        void Tab(string key,string symbol,string title,Action click=null){
            var row=Stack(true);
            Add(row,Glyph(symbol,Page==key?blue:grey,15));Add(row,Txt("  "+title,13,Page==key?blue:ink,true));
            var b=Add(tabs,Btn(row,click??(()=>Render(key)),Page==key?"soft":"link",10));
            if(key=="menu"){
                var menu=new ContextMenu();
                foreach(var id in groupOrder.Concat(new[]{"uninstall","cache","tools"})){
                    var item=new MenuItem{Header=id=="cache"?"Kho phần mềm USB":pages[id][1],Padding=new Thickness(9,5,9,5)};
                    item.Click+=(s,e)=>Render(id);menu.Items.Add(item);
                }
                b.Click+=(s,e)=>{menu.PlacementTarget=b;menu.Placement=System.Windows.Controls.Primitives.PlacementMode.Bottom;menu.IsOpen=true;};
            }
        }
        Tab("iso","\uE782","Cài Windows");Tab("copy","\uE8C8","Copy dữ liệu");Tab("home","\uE945","Setup 1 chạm");Tab("lab","\uE9D9","Test phần cứng");Tab("fix","\uE90F","Sửa lỗi");Tab("menu","\uE712","Công cụ  ﹀",()=>{});Tab("log","\uE81C","Nhật ký");
        return new Border{Child=nav,Background=B(white),Padding=M(20,10,12,10),BorderBrush=B(line),BorderThickness=M(0,0,0,1)};
    }
    StackPanel[] SplitStudio(){
        var grid=Add(main,new Grid());
        grid.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(1.65,GridUnitType.Star)});
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        var left=Add(grid,Stack());left.Margin=M(0,0,14);
        var right=Add(grid,Stack());Grid.SetColumn(right,1);
        return new[]{left,right};
    }
    StackPanel Card(Panel p,string title,string icon){
        var inner=Stack();Add(p,Box(inner,white,12,16,true)).Margin=M(0,0,0,12);
        var row=Add(inner,new DockPanel());row.Margin=M(0,0,0,12);
        Add(row,Glyph(icon));Add(row,Txt("   "+title,16,ink,true));
        return inner;
    }
    string MediaAction(string action,string path="",string sha="",int index=0,string dir="",System.Collections.Hashtable guard=null){
        using(var ps=PowerShell.Create()){
            if(action!="disks"&&action!="health"){
                int last=-1;string previousPhase="";
                ps.Streams.Progress.DataAdded+=(sender,e)=>{
                    var item=ps.Streams.Progress[e.Index];
                    if(item.RecordType!=ProgressRecordType.Processing)return;
                    int percent=item.PercentComplete;
                    if(item.Activity==previousPhase&&last==percent)return;
                    previousPhase=item.Activity;last=percent;
                    string display=item.Activity+(percent>=0?"   ·   "+percent+"%":"");
                    Dispatcher.BeginInvoke(new Action(()=>{if(working&&Page=="iso"&&statusText!=null)statusText.Text=display;}));
                };
            }
            ps.AddScript(Read("Media.ps1").Replace("#setupguard",Read("SetupGuard.ps1")).Replace("#newdisk",Read("NewDisk.ps1"))).AddArgument(action).AddArgument(path).AddArgument(sha).AddArgument(index).AddArgument(dir).AddArgument(guard);
            var lines=ps.Invoke();
            if(ps.Streams.Error.Count>0)throw new IOException(string.Join("\n",ps.Streams.Error.Select(e=>e.ToString())));
            return string.Join("\n",lines.Select(x=>x.ToString()));
        }
    }
    DiskRow[] ReadDisks()=>new JavaScriptSerializer().Deserialize<DiskRow[]>(MediaAction("disks"));
    static string TargetPlan(DiskRow[] rows){
        using(var ps=PowerShell.Create()){
            ps.AddScript(Read("Deployment.ps1")+"\nNew-HBLayout (ConvertFrom-Json -InputObject $args[0]) | ConvertTo-Json -Depth 5 -Compress").AddArgument(new JavaScriptSerializer().Serialize(rows));
            var result=ps.Invoke();
            if(ps.HadErrors||result.Count!=1)throw new IOException("Không xác minh được Windows và EFI.");
            return result.Single().ToString();
        }
    }
    async void Perform(string note,Func<Task<string>> run,bool cancel=false){
        if(working||busy)return;
        working=true;string page=Page;
        if(cancel)stopCopy=new CancellationTokenSource();
        void Status(string text){if(page=="copy")transferNote=text;else if(page=="lab"&&text.StartsWith("Chưa hoàn tất"))health=text;else studioNote=text;}
        Status(note);Note(note);
        try{
            Render(page);
            string result=await run();Status(result);if(!string.IsNullOrEmpty(result))Note(result);
        }catch(Exception e){Status("Chưa hoàn tất   ·   "+e.Message);Note("Chưa hoàn tất • "+e.Message);}
        finally{working=false;stopCopy?.Dispose();stopCopy=null;if(Page==page)Render(page);}
    }
    void RefreshDisks()=>Perform("Đang đọc phân vùng…",async()=>{disks=await Task.Run(ReadDisks);return "";});
    void StudioFoot(string note,string caption,Action click,bool enabled=true){
        main.IsEnabled=!working;
        if(working){
            if(stopCopy!=null)Add(footer,Btn("Dừng chép",()=>stopCopy?.Cancel()),Dock.Right);
            Add(footer,new ProgressBar{IsIndeterminate=true,Width=106,Height=5,Margin=new Thickness(12),Foreground=B(blue)},Dock.Right);
        }else Add(footer,Btn(caption,click,"primary",18),Dock.Right).IsEnabled=enabled;
        statusText=Add(footer,Txt(note,13,ink,true));statusText.MaxHeight=76;statusText.ToolTip=note;
    }
    void ChooseISO(){
        if(!Admin){Elevate(false);return;}
        var f=new OpenFileDialog{Filter="Windows|*.iso;*.wim;*.esd"};
        if(f.ShowDialog(this)!=true)return;
        sourceISO=f.FileName;media=null;scanOK="";selection=0;
        Perform("Đang tính SHA-256 và đọc các phiên bản Windows…",async()=>{
            media=await Task.Run(()=>new JavaScriptSerializer().Deserialize<MediaSet>(MediaAction("inspect",sourceISO)));
            return "Đã đọc bộ cài. Đối chiếu SHA-256 với nguồn Microsoft trước khi tiếp tục.";
        });
    }
    void Installation(){
        var c=SplitStudio();
        var top=Card(c[0],"Bộ cài Windows","\uE8B7");

        var hero=Add(top,Box(null,"#10244A",9,18));hero.Margin=M(0,0,0,10);
        string windows=media==null?"Windows 10  /  11":media.images[selection].name;
        var bg=new ImageBrush(BitmapFrame.Create(new MemoryStream(Bytes(windows.Contains("10 ")&&!windows.Contains("/")?"HB-Windows-10.png":"HB-Windows-11.png")))){Stretch=Stretch.UniformToFill};
        hero.Background=bg;
        var shade=Box(null,"#C709182F",9,18);
        var panel=new DockPanel();shade.Child=panel;hero.Child=shade;hero.Padding=new Thickness(0);
        Add(panel,Btn("Chọn bộ cài",ChooseISO),Dock.Right);
        var name=Add(panel,Stack());Add(name,Txt(windows,21,"#FFFFFF",true));
        Add(name,Txt(media==null?"ISO   ·   WIM   ·   ESD":Path.GetFileName(sourceISO),13,"#D1E6FF"));
        if(media!=null){
            var cb=Add(top,new ComboBox{ItemsSource=media.images,SelectedIndex=selection,Padding=new Thickness(7),FontSize=14});
            cb.SelectionChanged+=(s,e)=>{if(cb.SelectedIndex>=0){selection=cb.SelectedIndex;scanOK="";Render("iso");}};
            Add(top,new TextBox{Text=media.hash,IsReadOnly=true,FontFamily=new FontFamily("Consolas"),FontSize=12,Background=B(white),BorderThickness=new Thickness(0),Foreground=B(grey),Margin=M(0,7,0),ToolTip="SHA-256"});
        }else Add(top,Txt("Chọn tệp gốc Microsoft để xem phiên bản và dung lượng.",13,grey));
        var map=Card(c[0],"Sơ đồ ổ đĩa    ·    "+disks.Length+" ổ","\uEDA2");
        var controls=Add(map,new WrapPanel());
        Add(controls,Btn("Quét lại",RefreshDisks,"soft"));Add(controls,Btn("Quản lý phân vùng",()=>Open("diskmgmt.msc")));
        foreach(var d in disks){
            Add(map,Txt("Ổ "+d.number+"     "+d.name+"    ·    "+Capacity(d.size)+"    /    "+d.bus+"    /    "+d.style,13,ink,true)).Margin=M(0,13,0,7);
            var parts=Add(map,new Grid());
            foreach(var v in d.parts){
                parts.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(Math.Max(0.19,v.size/(double)Math.Max(1,d.size)),GridUnitType.Star)});
                var item=Stack();var box=Add(parts,Box(item,v.boot?pale:wash,7,9,true));Grid.SetColumn(box,parts.ColumnDefinitions.Count-1);box.Margin=M(0,0,4);
                var color=v.boot?blue:v.efi?"#B98032":grey;
                box.ToolTip="P"+v.number+"  "+v.id+"\n"+v.label+"  "+v.kind;
                Add(item,Txt(v.boot?"Windows  "+v.letter+":":v.efi?"Boot":v.letter!=""?v.letter+": "+v.label:v.kind,12.5,v.boot?blue:ink,true));
                Add(item,Txt(Capacity(v.size),12,grey)).Margin=M(0,3,0,6);
                Add(item,new ProgressBar{Height=4,BorderThickness=new Thickness(0),Background=B(line),Foreground=B(color),Value=v.free.HasValue?100-100d*v.free.Value/v.size:0});
            }
        }
        var os=disks.SelectMany(d=>d.parts).FirstOrDefault(p=>p.boot);
        if(os!=null){
            var system=disks.First(d=>d.parts.Contains(os));
            var esp=disks.SelectMany(d=>d.parts).FirstOrDefault(p=>p.efi);
            var target=Card(c[0],"Đối chiếu trước khi cài","\uE73E");
            Add(target,Txt("Windows   ·   Ổ "+system.number+"  /  P"+os.number+"  /  "+os.letter+":      •      BitLocker   ·   "+os.encryption,13,ink,true));
            Add(target,Txt(esp==null?"Chưa tìm thấy phân vùng boot":system.parts.Contains(esp)?"Boot   ·   P"+esp.number+"  /  "+Capacity(esp.size)+" trên cùng ổ Windows":"Cảnh báo • Phân vùng boot nằm trên ổ khác",13,grey)).Margin=M(0,5);
        }
        var modes=Card(c[1],"Hình thức cài đặt","\uE713");
        string[] titles={"Cài sạch sau sao lưu","Sửa chữa, giữ ứng dụng và dữ liệu","Cài trên SSD mới"};
        string[] hints={"Xóa ứng dụng và dữ liệu Windows sau xác nhận","Kiểm tra tương thích bằng Windows Setup","Chỉ SSD SATA/NVMe trống hoàn toàn • UEFI"};
        for(int i=0;i<3;i++){
            int k=i;var labels=Stack();Add(labels,Txt((k==installMode?"◉   ":"○   ")+titles[k],14,k==installMode?blue:ink,true));
            Add(labels,Txt(hints[k],12.5,grey)).Margin=M(19,3);
            var b=Add(modes,Btn(labels,()=>{installMode=k;studioNote="";scanOK="";Render("iso");},k==installMode?"soft":"link"));
            b.HorizontalContentAlignment=HorizontalAlignment.Left;
        }
        if(installMode==2){
            var empty=disks.Where(Candidate).ToArray();
            Add(modes,Txt(empty.Length==0?"Chưa thấy ổ RAW SATA hoặc NVMe phù hợp.":"Ổ RAW có thể còn dữ liệu. WinKit sẽ đọc toàn bộ trước khi ghi.",13,grey));
            foreach(var candidate in empty){
                Add(modes,Btn("Ổ "+candidate.number+"   "+candidate.name+"   "+Capacity(candidate.size),()=>{rawId=candidate.id;Render("iso");},rawId==candidate.id?"soft":""));
            }
        }
        var prep=Card(c[1],"Chuẩn bị dữ liệu","\uE72E");
        if(installMode!=2){
        Add(prep,Txt(backup==""?"Chưa chọn bản sao đã xác minh":backup,13,grey));
        var row=Add(prep,new WrapPanel());row.Margin=M(0,9,0,8);
        Add(row,Btn("Sao lưu",()=>Render("copy"),"soft"));
        Add(row,Btn("Kiểm tra bản sao",()=>{var dir=Folder("Thư mục có HB.json");if(dir!=null)VerifyCase(dir);}));
        if(backup!=""&&freshSources.TryGetValue(backup,out var saved)){
            Add(prep,Txt("Đã chép "+saved.Length+" mục nguồn trong phiên này",13,blue,true));
            foreach(var item in saved.Take(5))Add(prep,Txt(item,12,grey));
            if(saved.Length>5)Add(prep,Txt("Và "+(saved.Length-5)+" mục khác",12,grey));
        }else if(backup!="")Add(prep,Txt("Bản sao cũ chỉ dùng để khôi phục. Cài tự động cần bản sao mới trong phiên.",13,grey));
        }else Add(prep,Txt("Kiểm tra toàn ổ trước khi tạo GPT. Máy cần hỗ trợ UEFI. Không tháo ổ đến khi kết thúc.",13,grey));
        if(installMode!=1&&media!=null&&!HasIso){
            Add(prep,Btn("Chọn nơi xuất WIM",()=>{workFolder=Folder("Thư mục tạm ngoài ổ Windows")??workFolder;Render("iso");}));
            Add(prep,Txt(workFolder==""?"Chưa chọn thư mục tạm":workFolder,13,grey)).Margin=M(0,6);
        }
        if(HasIso){
            var storage=Add(prep,new WrapPanel{Margin=M(0,10,0,4)});
            Add(storage,Btn("Driver lưu trữ IRST / VMD",()=>{
                var picker=new OpenFileDialog{Filter="Driver lưu trữ|*.inf",Title="Chọn một INF SCSIAdapter chính hãng trong thư mục riêng"};
                if(picker.ShowDialog(this)==true){storageInf=picker.FileName;scanOK="";Render("iso");}
            }));
            if(storageInf!="")Add(storage,Btn("Bỏ",()=>{storageInf="";scanOK="";Render("iso");},"link"));
            Add(prep,Txt(storageInf==""?"Tùy chọn khi Windows cần driver lưu trữ":storageInf,12,grey));
        }
        Add(c[1],Txt(pc+"   ·   "+spec,12,grey));
        SetupFooter();
    }
    static string Folder(string label){
        using(var dlg=new System.Windows.Forms.FolderBrowserDialog{Description=label})
            return dlg.ShowDialog()==System.Windows.Forms.DialogResult.OK?dlg.SelectedPath:null;
    }
    static void Independent(string path,DiskRow[] rows){
        var letter=Path.GetPathRoot(path);
        var matches=rows.Where(d=>d.parts.Any(v=>v.letter!=""&&letter.Equals(v.letter+@":\",StringComparison.OrdinalIgnoreCase))).ToArray();
        if(matches.Length!=1||matches[0].parts.Any(p=>p.boot||p.efi)||rows.Count(d=>d.parts.Any(p=>p.boot))!=1||string.IsNullOrWhiteSpace(matches[0].id)||rows.Count(d=>d.id==matches[0].id)!=1)throw new IOException("Chọn bản sao trên ổ vật lý khác ổ Windows và ổ boot.");
    }
    void VerifyCase(string dir){
        backup="";scanOK="";
        Perform("Đang đối chiếu bản sao trên ổ riêng…",async()=>{
            await Task.Run(()=>{CheckCopy(dir);});
            backup=dir;
            return "Đã xác minh dữ liệu trong danh sách. Kiểm tra thêm các thư mục chưa chọn.";
        });
    }
    void Proceed(){
        if(media==null){ChooseISO();return;}
        if(backup==""&&installMode!=2){Render("copy");return;}
        if(installMode==1){Alert("Cần ISO Microsoft để giữ ứng dụng.");return;}
        var raw=disks.SingleOrDefault(d=>Candidate(d)&&d.id==rawId);
        if(installMode==2&&raw==null){Alert("Chọn ổ mới trong danh sách RAW. WinKit chỉ chuẩn bị bộ cài.");return;}
        if(workFolder==""){workFolder=Folder("Chọn nơi xuất WIM")??"";if(workFolder=="")return;}
        var ed=media.images[selection];
        var reviewed=disks;
        if(!Ask("Xuất một bản Windows ra thư mục mới. Bước này không cài Windows.\n"+sourceISO+"\n"+ed))return;
        scanOK="";
        Perform("Đang kiểm tra lại nguồn và dữ liệu…",async()=>{
            string result=await Task.Run(()=>{
                var rows=ReadDisks();
                if(installMode!=2)CheckCopy(backup);

                string plan=null;
                if(installMode==0){
                    plan=TargetPlan(reviewed);
                    if(plan!=TargetPlan(rows))throw new IOException("Bố cục ổ đã thay đổi. Quét lại trước khi xuất.");
                }
                if(installMode==2){
                    var found=rows.SingleOrDefault(d=>d.id==raw.id);
                    if(found==null||!Candidate(found)||found.size!=raw.size||found.serial!=raw.serial)throw new IOException("Ổ mới đã thay đổi.");
                    plan=new JavaScriptSerializer().Serialize(new{mode="empty",diskId=raw.id,serial=raw.serial,diskSize=raw.size});
                }
                Transfer.SafeFolder(workFolder);
                if(rows.Any(d=>d.parts.Any(p=>p.boot&&Path.GetPathRoot(workFolder).Equals(p.letter+@":\",StringComparison.OrdinalIgnoreCase))))throw new IOException("Thư mục tạm nằm trên phân vùng Windows.");
                var dir=Path.Combine(workFolder,"HB-WIM-"+Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(dir);
                string sha=MediaAction("export",sourceISO,media.hash,ed.number,dir);
                WriteFile(Path.Combine(dir,"install.wim.sha256"),sha+"  install.wim");
                if(plan!=null){
                    if(installMode==0){
                        var drive=rows.Single(d=>d.parts.Any(p=>p.letter!=""&&backup.StartsWith(p.letter+@":\",StringComparison.OrdinalIgnoreCase)));
                        using(var file=File.OpenRead(Path.Combine(backup,"HB.json")))
                        using(var alg=System.Security.Cryptography.SHA256.Create()){
                            string hash=BitConverter.ToString(alg.ComputeHash(file)).Replace("-","");
                            WriteFile(Path.Combine(dir,"case.json"),new JavaScriptSerializer().Serialize(new{id=Path.GetFileName(backup),diskId=drive.id,hash=hash}));
                        }
                    }
                    WriteFile(Path.Combine(dir,"layout.json"),plan);
                }
                return dir;
            });
            return "Đã xuất WIM • "+result;
        });
    }
    void CopyPage(){
        var c=SplitStudio();var list=Card(c[0],restoring?"Bản sao cần khôi phục":"Dữ liệu nguồn","\uE8B7");
        var row=Add(list,new WrapPanel());
        void Push(string s){if(s!=null&&!inputs.Contains(s,StringComparer.OrdinalIgnoreCase))inputs.Add(s);}
        if(!restoring){
            Add(row,Btn("+ Thư mục",()=>{Push(Folder("Chọn thư mục nguồn"));Render("copy");},"soft"));
            Add(row,Btn("Nhập đường dẫn",()=>{Push(TypedPath("Thư mục nguồn"));Render("copy");}));
            Add(row,Btn("+ Tệp",()=>{var f=new OpenFileDialog{Multiselect=true};if(f.ShowDialog(this)==true)foreach(var s in f.FileNames)Push(s);Render("copy");}));
            Add(row,Btn("Hồ sơ khác",()=>{
                var profile=Folder("Chọn thư mục người dùng, ví dụ C:\\Users\\Khach");
                if(profile==null)return;
                foreach(string dir in new[]{"Desktop","Documents","Downloads","Pictures","Music","Videos"}){
                    var path=Path.Combine(profile,dir);if(Directory.Exists(path))Push(path);
                }
                Render("copy");
            }));
            Add(row,Btn("Thư mục cá nhân",()=>{
                foreach(var f in new[]{Environment.SpecialFolder.DesktopDirectory,Environment.SpecialFolder.MyDocuments,Environment.SpecialFolder.MyPictures,Environment.SpecialFolder.MyMusic,Environment.SpecialFolder.MyVideos}){
                    string s=Environment.GetFolderPath(f);if(Directory.Exists(s))Push(s);
                }
                var dl=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),"Downloads");if(Directory.Exists(dl))Push(dl);
                Render("copy");
            }));
        }else Add(row,Btn("Chọn thư mục chứa HB.json",()=>{var dir=Folder("Mở thư mục đã sao lưu");if(dir!=null){inputs.Clear();Push(dir);Render("copy");}}));
        foreach(var path in inputs){
            var item=Add(list,new DockPanel{Margin=M(0,9)});
            Add(item,Btn("Bỏ",()=>{inputs.Remove(path);Render("copy");},"link"),Dock.Right);
            Add(item,Txt(path));
        }
        if(inputs.Count==0)Add(list,Txt("Chưa chọn dữ liệu.",14,grey)).Margin=M(0,18,0,10);
        var opts=Card(c[1],"Chế độ","\uE8C8");
        Add(opts,Check("Khôi phục từ bản sao HB",restoring,v=>{restoring=v;inputs.Clear();destination="";transferNote="";Render("copy");}));
        Add(opts,Txt("Tạo thư mục mới cho mỗi ca. Đọc lại từng tệp và so sánh SHA-256. Giữ nguyên bản gốc.",13,grey)).Margin=M(0,10,0,14);
        Add(opts,Btn("Chọn nơi lưu",()=>{destination=Folder("Thư mục đích")??destination;Render("copy");}));
        Add(opts,Btn("Nhập đường dẫn đích / LAN",()=>{destination=TypedPath("Thư mục đích")??destination;Render("copy");},"link"));
        Add(opts,Txt(destination==""?"Chưa chọn đích":destination,14,blue,true)).Margin=M(0,10);
        if(lastCopy!=""){
            var done=Card(c[1],"Ca gần nhất","\uE73E");Add(done,Txt(lastCopy,13,grey));
            Add(done,Btn("Mở thư mục",()=>Open(lastCopy))).Margin=M(0,8,0,8);
            Add(done,Btn("Kiểm tra để cài Windows",()=>{Render("iso");VerifyCase(lastCopy);},"soft"));
        }
        StudioFoot(transferNote==""?"Mỗi hồ sơ dùng một ca riêng. Kiểm tra thêm Zalo, OneDrive và dữ liệu ngoài hồ sơ.":transferNote,restoring?"Khôi phục":"Bắt đầu chép",()=>{
            var sources=inputs.ToArray();lastCopy="";
            Perform("Đang chuẩn bị…",async()=>{
                var progress=new Progress<string>(s=>{if(stopCopy!=null){statusText.Text=s;statusText.ToolTip=s;}});
                var t=new Transfer(stopCopy.Token,((IProgress<string>)progress).Report);
                lastCopy=await Task.Run(()=>t.Run(sources,destination,restoring));
                if(!restoring)freshSources[lastCopy]=sources;
                return "Đã đối chiếu tệp • "+lastCopy;
            },true);
        },inputs.Count>0&&destination!="");
    }
    void Hardware(){
        var c=SplitStudio();
        var list=Card(c[0],"Kiểm tra trực tiếp","\uE9D9");
        void Test(string name,Action action){
            if(!labResults.ContainsKey(name))labResults[name]=0;
            int state=labResults[name];
            var row=Add(list,new DockPanel{Margin=M(0,3,0,3)});
            void Choice(string label,int value){Add(row,Btn(label,()=>{labResults[name]=state==value?0:value;Render("lab");},state==value?"primary":""),Dock.Right);}
            Choice("Lỗi",2);Choice("Đạt",1);
            Add(row,Btn("Thử",action,"soft"),Dock.Right);
            Add(row,Txt(name,14,ink,true));
        }
        Test("Màn hình • điểm chết",()=>ScreenTest(false));Test("Bàn phím và chuột",()=>ScreenTest(true));
        Test("Loa và micro",()=>Open("mmsys.cpl"));Test("Camera",()=>Open("microsoft.windows.camera:"));
        Test("Bluetooth",()=>Open("ms-settings:bluetooth"));Test("Wi-Fi và LAN",()=>Open("ncpa.cpl"));
        Test("Cổng USB",()=>Open("devmgmt.msc"));Test("Máy in",()=>Open("ms-settings:printers"));
        var h=Card(c[1],"Thông tin máy","\uE770");Add(h,Txt(pc+"\n"+spec,14,ink,true));
        Add(h,Txt(health,13,grey)).Margin=M(0,14,0,14);
        Add(h,Btn("Đọc ổ đĩa, pin và lỗi thiết bị",()=>Perform("Đang đọc phần cứng…",async()=>{health=await Task.Run(()=>MediaAction("health"));return "";}),"soft"));
        Add(h,Btn("Kiểm tra bàn giao",()=>Render("check"))).Margin=M(0,9);
        StudioFoot(working?studioNote:labResults.Values.Count(v=>v==1)+" đạt     /     "+labResults.Values.Count(v=>v==2)+" lỗi     /     "+labResults.Values.Count(v=>v==0)+" chưa thử","Xuất biên bản",()=>{
            var f=new SaveFileDialog{Filter="Văn bản|*.txt",FileName="HB-"+DateTime.Now.ToString("yyyyMMdd-HHmmss")+".txt"};
            if(f.ShowDialog(this)==true)WriteFile(f.FileName,"Máy Tính Cường HB   •   0989 787 794\r\n"+DateTime.Now+"\r\n"+pc+"\r\n"+spec+"\r\n"+health+"\r\n"+string.Join("\r\n",labResults.Select(x=>x.Key+"   "+new[]{"Chưa thử","Đạt","Lỗi"}[x.Value])));
        });
    }
    void StudioTest(List<string> output){
        disks=ReadDisks();
        if(!disks.SelectMany(d=>d.parts).Any(v=>v.boot))throw new IOException("Boot missing");
        output.Add("Storage "+disks.Length);
        if(disks.Any(d=>d.style=="GPT"&&d.parts.Any(v=>v.boot)&&d.parts.Any(v=>v.efi))){
            if(TargetPlan(disks)!=TargetPlan(ReadDisks()))throw new Exception("Layout changed");
            output.Add("Layout OK");
        }
        foreach(var page in new[]{"copy","lab","iso"}){Render(page);Measure(new Size(1230,810));Arrange(new Rect(0,0,1230,810));UpdateLayout();output.Add("UI "+page);}
        string tmp=Path.Combine(Path.GetTempPath(),"HB-fixture-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tmp);
        try{
            var sample=new byte[4194304+512];
            bool Blank()=>CheckBlank(new MemoryStream(sample),sample.Length,n=>{});
            if(!Blank()||CheckBlank(new MemoryStream(new byte[8]),16,n=>{}))throw new Exception("Short disk");
            foreach(int offset in new[]{0,12345,sample.Length-1}){
                sample[offset]=1;if(Blank())throw new Exception("Nonempty disk");sample[offset]=0;
            }
            output.Add("Blank disk scan, short read and first/middle/end sentinels OK");
            var t=new Transfer(CancellationToken.None,s=>{});
            string src=Directory.CreateDirectory(Path.Combine(tmp,"Dữ liệu")).FullName;
            string dst=Directory.CreateDirectory(Path.Combine(tmp,"Đích")).FullName;
            File.WriteAllText(Path.Combine(src,"abc.txt"),"HB");File.WriteAllBytes(Path.Combine(src,"zero"),new byte[0]);
            string copy=t.Run(new[]{src},dst);
            t.TrialRestore(copy,t.Verify(copy));
            if(Directory.GetFiles(copy,"HB-Restore-*.tmp").Length!=0)throw new Exception("Leaked restore file");
            string restored=t.Run(new[]{copy},dst,true);
            if(t.Verify(restored).files.Count!=3)throw new Exception("restore");
            void Reject(Action a){try{a();}catch(IOException){return;}throw new Exception("Unsafe");}
            Reject(()=>t.Run(new[]{src},src));
            File.WriteAllText(Path.Combine(src,"abc.txt"),"ZZ");
            Reject(()=>t.CompareSources(t.Verify(copy),new[]{src}));
            File.WriteAllText(Path.Combine(src,"new.txt"),"ZZ");
            Reject(()=>t.CompareSources(t.Verify(copy),new[]{src}));
            try{new Transfer(new CancellationToken(true),null).Run(new[]{src},dst);throw new Exception("Ignored cancellation");}catch(OperationCanceledException){}
            File.WriteAllText(Path.Combine(copy,@"Dữ liệu\abc.txt"),"XX");
            Reject(()=>t.Verify(copy));
            var m=Path.Combine(restored,"HB.json");
            File.WriteAllText(m,File.ReadAllText(m).Replace("abc.txt",@"..\\abc.txt"));
            Reject(()=>t.Verify(restored));
            output.Add("Copy restore Unicode zero nested corruption traversal source changes cancellation OK");
        }finally{Directory.Delete(tmp,true);}
    }
}
}
#endif
