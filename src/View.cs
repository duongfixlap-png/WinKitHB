using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Globalization;
using System.Collections.Generic;
using System.Diagnostics;
using System.Management;
using System.Net.NetworkInformation;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Markup;
using System.Windows.Threading;
using Microsoft.Win32;

namespace HB{
partial class MainWindow {
    string ink="#12243B",grey="#50647B",line="#DFE6EE",white="#FFFFFF",wash="#F2F6FA",blue=Tech?"#195BDF":"#08766D",pale=Tech?"#E8F0FF":"#DEF4F0";
    bool dark;
    StackPanel main;
    DockPanel footer,root;
    ScrollViewer view;
    TextBox logBox;
    ProgressBar bar;
    TextBlock progress;
    string pc=Environment.MachineName, spec=Environment.OSVersion.Version.ToString();
    static Brush B(string color){return (Brush)new BrushConverter().ConvertFromString(color);}
    static Thickness M(double x,double y=0,double z=0,double t=0)=>new Thickness(x,y,z,t);
    static T Add<T>(Panel p,T el,Dock dock=Dock.Left) where T:UIElement {DockPanel.SetDock(el,dock);p.Children.Add(el);return el;}
    static StackPanel Stack(bool horizontal=false)=>new StackPanel{Orientation=horizontal?Orientation.Horizontal:Orientation.Vertical};
    TextBlock Txt(string s,double size=14,string color=null,bool bold=false){
        return new TextBlock{Text=s,FontSize=size,Foreground=B(color??ink),FontWeight=bold?FontWeights.SemiBold:FontWeights.Normal,TextWrapping=TextWrapping.Wrap,VerticalAlignment=VerticalAlignment.Center};
    }
    TextBlock Glyph(string s,string color=null,double size=17){var a=Txt(s,size,color??blue);a.FontFamily=new FontFamily("Segoe MDL2 Assets");a.TextWrapping=TextWrapping.NoWrap;return a;}
    Border Box(UIElement content,string color=null,int radius=11,int pad=0,bool outline=false){
        return new Border{Child=content,Background=B(color??white),CornerRadius=new CornerRadius(radius),Padding=new Thickness(pad),BorderThickness=new Thickness(outline?1:0),BorderBrush=B(line),SnapsToDevicePixels=true};
    }
    static ControlTemplate template=(ControlTemplate)XamlReader.Parse(@"<ControlTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' TargetType='Button'><Border x:Name='bd' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' Background='{TemplateBinding Background}' Padding='{TemplateBinding Padding}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' CornerRadius='7'><ContentPresenter VerticalAlignment='Center' HorizontalAlignment='{TemplateBinding HorizontalContentAlignment}'/></Border><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='bd' Property='BorderBrush' Value='#669DDF'/></Trigger><Trigger Property='IsPressed' Value='True'><Setter TargetName='bd' Property='Opacity' Value='0.68'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter TargetName='bd' Property='Opacity' Value='0.48'/></Trigger></ControlTemplate.Triggers></ControlTemplate>");
    Button Btn(object caption,Action action,string style="",int pad=12){
        var b=new Button{Content=caption is string?Txt((string)caption,13.5,style=="primary"?(Tech&&dark?"#062923":"#FFFFFF"):style=="link"&&!dark?blue:ink,true):caption,Template=template,Background=B(style=="primary"?blue:style=="soft"?pale:style=="link"?"Transparent":white),BorderBrush=B(style==""?line:"Transparent"),BorderThickness=new Thickness(1),Padding=M(pad,8,pad,8),Cursor=Cursors.Hand,HorizontalContentAlignment=HorizontalAlignment.Center,Margin=M(0,0,5,0)};
        b.Click+=(s,e)=>{try{action();}catch(Exception ex){Alert(ex.Message);}};return b;
    }
    CheckBox Check(string label,bool val,Action<bool> on){
        var a=new CheckBox{IsChecked=val,VerticalAlignment=VerticalAlignment.Center,VerticalContentAlignment=VerticalAlignment.Center,Margin=M(4,4,13,4),Cursor=Cursors.Hand,Content=Txt(label,13,ink,true)};
        a.Click+=(s,e)=>on(a.IsChecked==true);return a;
    }
    void Alert(string text)=>MessageBox.Show(this,text,"Máy Tính Cường HB",MessageBoxButton.OK,MessageBoxImage.Information);
    bool Ask(string text,string title="Xác nhận")=>MessageBox.Show(this,text,title,MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes;
    void Open(string path,string args=""){Process.Start(new ProcessStartInfo(path,args){UseShellExecute=true});}
    void ToggleTheme(){
        dark=!dark;
        white=dark?"#1D2A40":"#FFFFFF";wash=dark?"#101A2C":"#F2F6FA";line=dark?"#32445B":"#DFE6EE";ink=dark?"#F2F6FF":"#12243B";grey=dark?"#C1CDE0":"#50647B";pale=dark?"#32445B":Tech?"#E8F0FF":"#DEF4F0";

#if TECH
        StudioColors();
#endif
        Render(Page);
    }
    public MainWindow(){
        InitData();
        Title=WindowTitle;
        PreviewMouseDown+=(s,e)=>interacted=true;PreviewKeyDown+=(s,e)=>interacted=true;
        Width=Math.Min(1260,SystemParameters.WorkArea.Width);Height=Math.Min(855,SystemParameters.WorkArea.Height);MinWidth=860;MinHeight=560;
        WindowStartupLocation=WindowStartupLocation.CenterScreen;
        FontFamily=new FontFamily("Segoe UI");UseLayoutRounding=true;
        Icon=BitmapFrame.Create(new MemoryStream(Bytes("hb.ico")));
        try{
            using(var q=new ManagementObjectSearcher("SELECT Model,TotalPhysicalMemory FROM Win32_ComputerSystem"))
                foreach(ManagementObject m in q.Get()){
                    pc=m["Model"]+"   ·   "+Environment.MachineName;
                    spec="Windows "+(Environment.OSVersion.Version.Build>=22000?"11":"10")+"    /    Build "+Environment.OSVersion.Version.Build+"    /    "+Math.Round(Convert.ToDouble(m["TotalPhysicalMemory"])/1073741824)+" GB RAM";
                }
        }catch{}

#if TECH
        StudioStart();
#else
        Render("home");
#endif
        Closing+=(s,e)=>{if(busy){e.Cancel=true;Alert("Đang chạy. Chọn Dừng sau bước này và đợi tác vụ hiện tại hoàn tất.");}};
        Loaded+=(s,e)=>Startup();
    }
    void Snapshot(){
        var element=(FrameworkElement)Content;
        element.Measure(new Size(1230,810));element.Arrange(new Rect(0,0,1230,810));element.UpdateLayout();
        var bmp=new RenderTargetBitmap(1230,810,96,96,PixelFormats.Pbgra32);
        bmp.Render(element);var png=new PngBitmapEncoder();png.Frames.Add(BitmapFrame.Create(bmp));using(var f=File.Create(Exe+".png"))png.Save(f);
    }

    Border Side(){
        var side=Stack();
        var brand=Add(side,Stack(true));brand.Margin=M(0,8,0,11);
        var img=new BitmapImage();img.BeginInit();img.StreamSource=new MemoryStream(Bytes("hb.jpg"));img.CacheOption=BitmapCacheOption.OnLoad;img.EndInit();
        Add(brand,new Image{Source=img,Width=53,Height=40,Margin=M(0,0,5)});
        var names=Add(brand,Stack());Add(names,Txt("Máy Tính Cường HB",14,ink,true));Add(names,Txt(Tech?"KỸ THUẬT VIÊN":"HỖ TRỢ MÁY TÍNH",10.5,grey,true));
        void TitleRow(string word){Add(side,Txt(word,10.5,grey,true)).Margin=M(12,11,0,3);}
        void Nav(string id,string icon,string text){
            var selected=Page==id;var c=selected&&!dark?blue:ink;
            var pair=Stack(true);Add(pair,Glyph(icon,selected?c:grey,15)).Margin=M(1,0,12);
            Add(pair,Txt(text,13.2,c,selected));
            var b=Add(side,Btn(pair,()=>Render(id),selected?"soft":"link"));
            b.HorizontalContentAlignment=HorizontalAlignment.Left;b.Padding=M(10,6,6,6);b.Margin=M(0,0,0,1);b.IsEnabled=!busy;
        }
        Nav("home",Tech?"\uE945":"\uE80F",Tech?"Setup 1 chạm":"Trang chính");
        for(int i=0;i<groupOrder.Length;i++){
            if(i==0)TitleRow("CÀI ĐẶT");if(i==6)TitleRow("WINDOWS");if(i==11)TitleRow("CÔNG CỤ");
            Nav(groupOrder[i],glyph[i],pages[groupOrder[i]][1]);
            if(i==0)Nav("uninstall","\uE74D","Gỡ ứng dụng");
        }
        Nav("fix","\uE90F","Sửa lỗi");Nav("tools","\uE70F","Tiện ích & kiểm tra");
        if(Tech)Nav("cache","\uE7B8","Kho phần mềm");Nav("log","\uE81C","Nhật ký");
        var info=Add(side,Box(Stack(),wash,9,10));info.Margin=M(0,15,0,0);
        var links=(StackPanel)info.Child;
        Add(links,Txt("0989 787 794",16,dark?ink:"#B60D26",true));
        var web=Add(links,Txt("sualaptopbacninh.com",12,grey));web.Cursor=Cursors.Hand;web.MouseLeftButtonUp+=(s,e)=>Open("https://sualaptopbacninh.com/");
        return new Border{Child=new ScrollViewer{Content=side,VerticalScrollBarVisibility=ScrollBarVisibility.Auto},Background=B(white),Width=224,Padding=M(11,4,7,10),BorderBrush=B(line),BorderThickness=M(0,0,1)};
    }
    void Render(string p){
        Page=p;
        root=new DockPanel{Background=B(wash)};Content=root;

#if TECH
        Add(root,StudioNav(),Dock.Top);
#else
        Add(root,Side());
#endif
        var page=Add(root,new DockPanel());
        var header=Add(page,new DockPanel{Margin=M(24,13,20,12)},Dock.Top);
        var title=p=="iso"?"Cài Windows":p=="copy"?"Copy dữ liệu":p=="lab"?"Test phần cứng":p=="home"?(Tech?"Setup 1 chạm":"Công cụ máy tính"):p=="cache"?"Kho phần mềm trên USB":pages[p][1];
        Add(header,Btn(Glyph(dark?"\uE706":"\uE708",grey),ToggleTheme,"",9),Dock.Right).ToolTip="Đổi sáng / tối";
        var admin=Add(header,Btn(Admin?"Quản trị viên":"Mở với quyền quản trị",()=>Elevate(false),"",10),Dock.Right);admin.IsEnabled=!busy&&!Admin;
        if(p=="home"&&Tech)Add(header,Btn("Lưu cấu hình",()=>{WriteFile(SavePath,Json.Serialize(Current()));Alert("Đã lưu cấu hình vào "+SavePath);}),Dock.Right);
        Add(header,Txt(title,23,ink,true));
        footer=new DockPanel();Add(page,new Border{Child=footer,Background=B(white),Padding=M(20,12,18,12),BorderBrush=B(line),BorderThickness=M(0,1)},Dock.Bottom);
        main=Stack();main.Margin=M(24,0,24,16);
        view=Add(page,new ScrollViewer{Content=main,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled});

#if TECH
        if(p=="iso"){Installation();return;}
        if(p=="copy"){CopyPage();return;}
        if(p=="lab"){Hardware();return;}
#endif
        if(p=="log"){LogView();return;}
        if(p=="uninstall"){UninstallView();return;}
        if(p=="home")Home();
        else if(p=="tools")Tools();
        else Details(p);
        Foot();
    }
    void Foot(){
        footer.Children.Clear();
        if(Page=="tools"||(!Tech&&Page=="home")){
            Add(footer,Btn("Sửa lỗi",()=>Render("fix"),"primary",20),Dock.Right);
            Add(footer,Btn("Nhật ký",()=>Render("log")),Dock.Right);
            Add(footer,Txt("Hỗ trợ kỹ thuật   ·   0989 787 794",14,ink,true));return;
        }
        var tasks=JobsFor(Page);
        string caption=Page=="home"?"Bắt đầu Setup":Page=="cache"?"Cập nhật kho":Page=="fix"?"Tự động sửa":Page=="check"?"Kiểm tra":Page=="apps"||Page=="office"||Page=="runtime"?"Cài đặt":"Áp dụng";
        var run=Add(footer,Btn(caption,()=>Confirm(JobsFor(Page),Page=="cache"?"refresh":"install"),"primary",18),Dock.Right);
        run.IsEnabled=tasks.Length>0;
        if(Page=="cache")Add(footer,Btn("Tải phần thiếu",()=>Confirm(JobsFor(Page),"cache")),Dock.Right);
        else Add(footer,Btn("Xem lại",()=>Review(JobsFor(Page))),Dock.Right);
        if(CanDeliver(Page))Add(footer,Check("Để lại bản máy khách",leave,v=>{leave=v;Foot();}),Dock.Right);
        if(Page=="home"){
            Add(footer,Check("Tự khởi động lại",autoRestart,v=>autoRestart=v),Dock.Right);
        }else Add(footer,Btn("Trang chính",()=>Render("home"),"link"),Dock.Right);
        Add(footer,Txt("Đã chọn "+tasks.Length+" tác vụ",14,ink,true));
    }
    void Home(){
        var top=new DockPanel{Margin=M(21,14,18,15)};
        var hero=Add(main,Box(top,Tech?"#1147B7":"#0A6965",14));
        hero.Background=new LinearGradientBrush(Tech?Color.FromRgb(18,48,125):Color.FromRgb(10,55,66),Tech?Color.FromRgb(29,101,226):Color.FromRgb(15,132,128),15);
        var pcmark=Add(top,DeviceArt(),Dock.Right);pcmark.Margin=M(12,-10,0,-10);
        var meta=Add(top,Stack());
        Add(meta,Txt((NetworkInterface.GetIsNetworkAvailable()?"●  Có kết nối mạng":"○  Chưa có kết nối mạng")+"    /    "+(Tech?"Bộ cài cạnh WinKitHB.exe":"Chỉ tải trực tuyến · tự dọn bộ cài tạm"),12,"#D3F4FF",true));
        Add(meta,Txt(pc,22,"White",true)).Margin=M(0,3,0,4);Add(meta,Txt(spec,13,"#ECF6FF"));
        var modes=Add(main,new WrapPanel{Margin=M(0,13,0,13)});
        if(Tech){
            Add(main,Txt("Setup cài bộ 849 tệp font và đặt hình nền HB theo bản Windows. UAC tắt sau khi khởi động lại. Chỉ chạy khi chủ máy đồng ý. BitLocker giữ nguyên.",14,ink,true));
            if(JobsFor("home").Any(j=>j.Id=="setupManual"))Add(main,Txt("Sau khi xác nhận hết bản vá và driver phù hợp, Windows Update sẽ hỏi trước khi tải trên máy hỗ trợ.",13,grey));
            for(int n=0;n<tabs.Length;n++){int k=n;Add(modes,Btn(tabs[k],()=>{Preset(k);Render("home");},Profile==k?"primary":"",13));}
        }
        Add(modes,Btn("Sửa lỗi",()=>Render("fix"),Tech?"soft":"primary",17));
        Add(modes,Btn("Tiện ích",()=>Render("tools")));
        if(Tech)Add(modes,Btn("Chỉ cài bản khách",()=>Confirm(new[]{client},"install"),"soft"));
        var columns=Add(main,new UniformGrid{Columns=2});
        for(int col=0;col<2;col++){
            var list=Stack();var card=Add(columns,Box(list,white,12,0,true));card.Margin=col==0?M(0,0,8):M(8);
            Add(list,Txt(col==0?"Phần mềm & thiết bị":"Windows & kiểm tra",16,ink,true)).Margin=M(17,11,14,10);
            for(int i=col*6;i<col*6+6;i++){
                int k=i;var id=groupOrder[k];var sub=jobs.Where(j=>j.Group==id).ToArray();
                var row=new DockPanel{Margin=M(11,4,8,4)};
                row.SetBinding(FrameworkElement.MinHeightProperty,new System.Windows.Data.Binding("ActualHeight"){Source=this,Converter=new RowHeight()});
                Add(list,new Border{Child=row,BorderBrush=B(line),BorderThickness=M(0,1)});
                int count=sub.Count(j=>j.Selected);
                if(Tech){
                    var check=Check("",count>0,on=>{
                        if(on&&!sub.Any(j=>j.Defaults.Length>0)){Render(id);return;}
                        foreach(var j in sub)j.Selected=on&&j.Defaults.Length>0;
                        Profile=4;Render("home");
                    });
                    check.Margin=M(4,0,5);Add(row,check);
                }
                var body=new DockPanel();
                Add(body,Glyph("\uE76C",grey,12),Dock.Right).Margin=M(6,0,4);
                if(Tech&&count>0)Add(body,Txt(count.ToString(),12,grey,true),Dock.Right);
                string[] colors={"#1965D9","#DC4A18","#8954C9","#B2368F","#088287","#D92C48"};
                var tile=Add(body,Box(Glyph(glyph[i],dark?"White":colors[i%6],18),wash,9,8));tile.Margin=M(0,0,10);
                var text=Add(body,Stack());Add(text,Txt(pages[id][1],14,ink,true));Add(text,Txt(groupHints[k],12,grey));
                var a=Add(row,Btn(body,()=>Render(id),"link"));a.Padding=M(3,3,0,3);a.HorizontalContentAlignment=HorizontalAlignment.Stretch;
            }
        }
    }


    sealed class RowHeight:System.Windows.Data.IValueConverter{
        public object Convert(object v,Type target,object par,CultureInfo c)=>Math.Max(44,Math.Min(77,((double)v-448)/6));
        public object ConvertBack(object v,Type target,object par,CultureInfo c)=>throw new NotSupportedException();
    }
    Viewbox DeviceArt(){
        var c=new Canvas{Width=272,Height=102};
        void Part(string geo,string color){Add(c,new System.Windows.Shapes.Path{Data=Geometry.Parse(geo),Fill=B(color)});}
        Part("M 18,74 L 100,33 185,77 253,43 254,44 185,78 100,34 18,75 Z M 65,100 L 180,42 250,77 250,78 180,43 65,101 Z","#608ADFFF");
        Part("M 126,3 L 220,23 207,79 112,56 Z","#BEEFFF");
        Part("M 128,6 L 217,25 205,76 115,55 Z","#0B3159");
        Part("M 130,9 L 214,27 203,73 118,53 Z","#279DDB");
        Part("M 118,53 Q 170,48 200,24 L 214,27 203,73 Z","#2364D5");
        Part("M 112,56 L 207,79 159,101 63,76 Z","#91CCFB");
        Part("M 112,55 L 207,78 159,98 63,74 Z","#D5EFFF");
        Part("M 113,59 L 193,78 169,88 90,69 Z","#2A6CC4");
        Part("M 116,77 L 142,84 130,89 104,82 Z","#A2D5F7");
        Part("M 157,26 L 168,29 165,40 154,37 Z M 170,29 L 181,32 178,43 167,40 Z M 154,39 L 165,42 162,53 151,50 Z M 167,42 L 178,45 175,56 164,53 Z","White");
        Part("M 50,28 L 68,37 50,46 32,37 Z M 225,67 L 240,60 255,67 240,74 Z","#98E2FF");
        return new Viewbox{Child=c,Width=229,Height=91};
    }
    static string Fold(string s)=>new string(s.ToLowerInvariant().Replace('đ','d').Normalize(NormalizationForm.FormD).Where(c=>CharUnicodeInfo.GetUnicodeCategory(c)!=UnicodeCategory.NonSpacingMark).ToArray());
    ComboBox Choice(Panel box,string key,params string[] values){
        var c=Add(box,new ComboBox{ItemsSource=values,SelectedItem=opts[key],Margin=M(0,3,8,3),Padding=M(6,5,8,5),MinWidth=84});
        c.SelectionChanged+=(s,e)=>opts[key]=(string)c.SelectedItem;return c;
    }
    void ChoosePath(string key,string name,bool folder=false){
        if(folder){
            using(var f=new System.Windows.Forms.FolderBrowserDialog{Description=name}){if(f.ShowDialog()==System.Windows.Forms.DialogResult.OK)opts[key]=f.SelectedPath;}
        }else{
            var f=new OpenFileDialog{Title=name,Filter=key=="Iso"?"Office|*.iso;*.img":key=="Inf"?"Driver Canon|*.inf":"Bộ cài|*.msi;*.exe"};
            if(f.ShowDialog(this)==true)opts[key]=f.FileName;
        }
        if(key!="Iso"&&key!="Inf")jobs.First(j=>j.Id==key).Selected=true;
        Render(Page);
    }
    TextBox Field(string text,string tip,int width=250)=>new TextBox{Text=text,ToolTip=tip,FontSize=14,Padding=M(9,6,9,6),BorderBrush=B(line),Width=width,Margin=M(4,3,10,3),VerticalContentAlignment=VerticalAlignment.Center};
    string CaptStatus(){
        try{
            using(var query=new ManagementObjectSearcher("SELECT Name,DriverPath,ConfigFile,DataFile FROM Win32_PrinterDriver WHERE Name='Canon LBP2900,3,Windows x64'"))
            using(var results=query.Get()){
                foreach(ManagementObject d in results){
                    if(new[]{"DriverPath","ConfigFile","DataFile"}.All(k=>File.Exists(d[k] as string)))
                        return "Canon LBP2900  ·  Đã cài driver x64. Máy in có thể chưa hiện trong Printers khi chưa cắm USB.";
                    return "Canon LBP2900  ·  Đã đăng ký nhưng thiếu tệp driver. Chọn cài lại để kiểm tra.";
                }
                return "Canon LBP2900  ·  Chưa thấy driver CAPT x64 trong dịch vụ in.";
            }
        }catch{return "Canon LBP2900  ·  Chưa đọc được trạng thái. Bấm Xem driver đã cài để kiểm tra.";}
    }
    void Details(string p){
        string desc=p=="cache"?"Bản mới chờ cài sẽ thay bản cũ sau khi cài và kiểm tra thành công. Kho  ·  "+Path.Combine(Root,"Packages"):pages[p][2];
        var note=Add(main,Box(Txt(desc,13,ink),pale,9,12));note.Margin=M(0,0,0,9);
        var js=jobs.Where(j=>p=="cache"?j.Download:j.Group==p).ToArray();
        if(p=="canon")Add(main,Txt(CaptStatus(),14,ink,true)).Margin=M(0,0,0,8);
        if(p=="drivers")Add(main,Btn("Cài bản vá và driver, gồm cả driver tùy chọn",()=>{
            var ids=new[]{"winpatch","wu","optional","rescan","pending"};
            Confirm(ids.Select(id=>jobs.Single(j=>j.Id==id)).ToArray(),"install");
        },"soft")).Margin=M(0,0,0,9);
        if(p=="office")Add(main,Btn("Gỡ Office cũ trước khi cài",()=>{appFilter="Office";Render("uninstall");},"soft")).Margin=M(0,0,0,9);
        if(p=="office"||p=="cache"){
            var config=Add(main,new WrapPanel{Margin=M(0,0,0,8)});
            Add(config,Txt("Office   ",14,ink,true));
            Choice(config,"Year","2016","2019","2021","2024");Choice(config,"Edition","Volume","Retail");Choice(config,"Arch","64","32");Choice(config,"Language","en-us","vi-vn");
            if(p=="office"&&Tech){
                Add(config,Btn("Chọn ISO / IMG",()=>ChoosePath("Iso","Chọn bộ cài Office")));
                Add(config,Btn("Dùng ODT",()=>{opts["Iso"]="";Render(Page);},"link"));
            }
            if(p=="office")Add(main,Txt((string)opts["Iso"]==""?"ODT  ·  Office Professional Plus. Chọn đúng phiên bản đã được cấp phép.":"ISO  ·  "+opts["Iso"]+"\nClick-to-Run dùng cấu hình đã chọn và cần ODT trong kho hoặc Internet. MSI dùng bộ ứng dụng và ngôn ngữ trên đĩa.",13,grey)).Margin=M(0,0,0,8);
        }
        if(p=="fix"||p=="canon"){
            var source=Add(main,new WrapPanel{Margin=M(0,0,0,7)});
            Add(source,Btn("Chọn INF Canon",()=>ChoosePath("Inf","Chọn INF chính hãng đã giải nén")));
            if(p=="canon")Add(source,Btn("Xem driver đã cài",()=>Sys("printui.exe","/s /t2")));
            if((string)opts["Inf"]!="")Add(source,Btn("Bỏ INF",()=>{opts["Inf"]="";Render(p);}));
            Add(source,Txt((string)opts["Inf"]==""?"LBP2900 tự tải CAPT khi cần. INF chọn tay được ưu tiên.":(string)opts["Inf"],12.5,grey));
        }
        if(p=="fix"){
            var cfg=Add(main,new WrapPanel{Margin=M(0,0,0,7)});
            Add(cfg,Txt("Máy in   ",13,ink,true));
            try{
                var printers=System.Drawing.Printing.PrinterSettings.InstalledPrinters.Cast<string>().ToArray();
                Choice(cfg,"Printer",printers).Width=225;
            }catch{Add(cfg,Txt("Chưa đọc được máy in",13,grey));}
            Add(cfg,Txt("  LAN  ",13,ink,true));var lan=Add(cfg,Field((string)opts["Share"],@"\\máy-chủ\tên-chia-sẻ",230));lan.TextChanged+=(s,e)=>opts["Share"]=lan.Text;
            Add(cfg,Btn("Quét lại",()=>Render(p)));
        }
        if(p=="apps"||p=="runtime"){
            var option=Add(main,new WrapPanel{Margin=M(0,0,0,8)});
            Add(option,Check("Cài lại cả khi trùng phiên bản",(bool)opts["Force"],v=>opts["Force"]=v));
            Add(option,Txt("Tự nâng cấp ứng dụng đã chọn khi có bản mới hơn.",13,grey));
            if(p=="apps")Add(option,Check("EVKey khởi động cùng Windows",(bool)opts["AutoKey"],v=>opts["AutoKey"]=v));
        }
        var row=Add(main,new WrapPanel{Margin=M(0,0,0,9)});Add(row,Txt("Tìm",13,grey,true));
        var search=Add(row,Field("","Tìm theo tên hoặc mô tả",215));
        var list=Stack();
        var tiles=new List<Tuple<Job,Border>>();
        if(new[]{"apps","runtime","cache","check"}.Contains(p))Add(row,Btn("Chọn tất cả",()=>{foreach(var j in js){if(p=="cache")j.Cache=true;else j.Selected=true;}if(p!="cache")Profile=4;Render(p);}));
        Add(row,Btn("Bỏ chọn",()=>{foreach(var j in js){if(p=="cache"){j.Cache=false;continue;}j.Selected=false;j.Disabled=false;}if(p!="cache")Profile=4;Render(p);}));
        if(p=="cache")Add(row,Btn("Mở thư mục",()=>{var dir=Path.Combine(Root,"Packages");Directory.CreateDirectory(dir);Open(dir);}));
        if(p=="apps")Add(row,Btn("Trang Cục Thuế",()=>Open("https://dichvucong.gdt.gov.vn/tthc/trogiup/views"),"link"));
        if(p=="features")Add(row,Btn("Quản lý trong Windows",()=>Sys("optionalfeatures.exe"),"link"));
        if(p=="perf")Add(main,Btn("Chẩn đoán và phản hồi trong Windows",()=>Open("ms-settings:privacy-feedback"),"link")).HorizontalAlignment=HorizontalAlignment.Left;
        if(p=="perf"){
            Add(row,Btn("Ứng dụng khởi động",()=>Open("ms-settings:startupapps")));
            Add(row,Btn("Khôi phục mục đã tắt",()=>Confirm(new[]{new Job("startupUndo","Khôi phục các mục khởi động WinKit đã tắt","perf")},"install"),"soft"));
        }
        Add(main,Box(list,white,10,5,true));
        foreach(var j in js){
            var item=new DockPanel{Margin=M(10,8,8,8)};
            var wrap=Add(list,new Border{Child=item,BorderBrush=B(line),BorderThickness=M(0,0,0,1)});
            tiles.Add(Tuple.Create(j,wrap));
            var cb=Add(item,Check("",p=="cache"?j.Cache:j.Selected,v=>{
                if(p=="cache"){j.Cache=v;Foot();return;}
                j.Selected=v;Profile=4;
                if(v&&new[]{"restore","restoreOn","restoreOff"}.Contains(j.Id)){
                    foreach(var other in js.Where(o=>o!=j&&new[]{"restore","restoreOn","restoreOff"}.Contains(o.Id)))other.Selected=false;
                    double y=view.VerticalOffset;Render(p);view.ScrollToVerticalOffset(y);return;
                }
                if(v&&(j.Id=="searchIcon"||j.Id=="reg:TaskbarSearch")){
                    jobs.Single(o=>o.Id==(j.Id=="searchIcon"?"reg:TaskbarSearch":"searchIcon")).Selected=false;
                    double y=view.VerticalOffset;Render(p);view.ScrollToVerticalOffset(y);return;
                }
                if(v&&(j.Id=="high"||j.Id=="balanced"||new[]{"wuon","wuoff","wumanual"}.Contains(j.Id))){
                    foreach(var other in js.Where(o=>o!=j&&(o.Id=="high"||o.Id=="balanced"||new[]{"wuon","wuoff","wumanual"}.Contains(o.Id))))other.Selected=false;
                    double y=view.VerticalOffset;Render(p);view.ScrollToVerticalOffset(y);
                }
                Foot();
            }));
            string text=j.Desc;
            if(p=="features"){
                var op=Add(item,new ComboBox{ItemsSource=new[]{"Bật","Tắt"},SelectedIndex=j.Disabled?1:0,MinWidth=85,Padding=new Thickness(5)},Dock.Right);
                op.SelectionChanged+=(s,e)=>{j.Disabled=op.SelectedIndex==1;cb.IsChecked=j.Selected=true;Profile=4;Foot();};
            }
            if(j.Id.StartsWith("canon:"))Add(item,Btn("Canon ↗",()=>CanonSite(j.Id.Split(':')[1]),"link"),Dock.Right);
            if(j.Id=="esign"||j.Id=="itax"||new[]{"abc","vni","fontcustom"}.Contains(j.Id)){
                var path=(string)opts[j.Id];
                Add(item,Btn("Chọn nguồn",()=>ChoosePath(j.Id,j.Name,j.Group=="fonts")),Dock.Right);
                if(!string.IsNullOrEmpty(path))text=path;
            }
            if(p=="cache"){
                string key=j.Id.Replace("app:","");
                var dir=Path.Combine(Root,"Packages",key=="office"?"Office":key);
                bool exists=key=="office"?Directory.Exists(dir):Directory.Exists(dir)&&Directory.EnumerateFiles(dir,"install.*").Any();
                bool pending=Directory.Exists(dir)&&Directory.EnumerateFiles(dir,"candidate.*").Any(f=>!f.EndsWith(".hbs")&&!f.EndsWith(".partial"));
                Add(item,Txt(pending?"Bản mới chờ cài":exists?"Có dữ liệu":"Chưa tải",13,exists?"#0B9974":grey,true),Dock.Right);
            }
            var labels=Add(item,Stack());Add(labels,Txt(j.Name,14,ink,true));Add(labels,Txt(text,12.5,grey));
            labels.Cursor=Cursors.Hand;labels.MouseLeftButtonUp+=(s,e)=>{cb.IsChecked=!cb.IsChecked;cb.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent));};
        }
        search.TextChanged+=(s,e)=>{foreach(var tile in tiles)tile.Item2.Visibility=Fold(tile.Item1.Name+" "+tile.Item1.Desc+" "+tile.Item1.Id).Contains(Fold(search.Text))?Visibility.Visible:Visibility.Collapsed;};
    }
    void CanonSite(string m){
        var codes=new Dictionary<string,string>{{"2900","0100278201"},{"3000","0100274001"},{"3300","0100276401"},{"6030","0101058901"},{"6230","0101059301"},{"3010","0100367301"},{"241","0100772902"},{"244","0100772901"},{"251","imageCLASS%20LBP251dw/model"}};
        Open("https://vn.canon/en/support/"+codes[m]);
    }
    void Sys(string file,string args="")=>Open(Path.Combine(Environment.SystemDirectory,file),args);
    void Tools(){
        UniformGrid tiles=null;
        void Heading(string label){Add(main,Txt(label,16,ink,true)).Margin=M(0,6,0,9);tiles=Add(main,new UniformGrid{Columns=3});}
        void Link(string name,Action click){var b=Add(tiles,Btn(name,click));b.Margin=M(0,0,8,8);}
        Heading("Kiểm tra trực tiếp");
        Link("Thử màu màn hình",()=>ScreenTest(false));Link("Bàn phím & chuột",()=>ScreenTest(true));
        Link("Camera",()=>Open("microsoft.windows.camera:"));Link("Loa và micro",()=>Sys("control.exe","mmsys.cpl"));Link("Bluetooth",()=>Open("ms-settings:bluetooth"));Link("Mạng Wi-Fi",()=>Open("ms-settings:network-wifi"));
        Heading("Quản trị Windows");
        foreach(var pair in new[]{"Thiết bị|devmgmt.msc","Quản lý ổ đĩa|diskmgmt.msc","Dịch vụ|services.msc","Nhật ký hệ thống|eventvwr.msc","Task Manager|taskmgr.exe","Thông tin hệ thống|msinfo32.exe","DirectX|dxdiag.exe","Gỡ phần mềm|appwiz.cpl","Kết nối mạng|ncpa.cpl","Khôi phục hệ thống|rstrui.exe","Nguồn điện|powercfg.cpl","Ngày giờ|timedate.cpl"}){
            var f=pair.Split('|');Link(f[0],()=>Sys(f[1]));
        }
        Link("Máy in",()=>Open("ms-settings:printers"));Link("Windows Update",()=>Open("ms-settings:windowsupdate"));Link("Điểm khôi phục",()=>Sys("SystemPropertiesProtection.exe"));
        Heading("Nguồn chính hãng & hỗ trợ");
        Link("Canon Việt Nam",()=>Open("https://vn.canon/en/support"));Link("eSigner và iTaxViewer",()=>Open("https://dichvucong.gdt.gov.vn/tthc/trogiup/views"));Link(".NET Framework 3.5",()=>Open("https://learn.microsoft.com/en-us/dotnet/framework/install/dotnet-35-windows-11"));
        Link("Cốc Cốc",()=>Open("https://coccoc.com/download"));Link("Máy Tính Cường HB",()=>Open("https://sualaptopbacninh.com/"));Link("Giấy phép",()=>ShowText("WinUtil · MIT  /  Noto Sans · OFL",Read("LICENSE-WinUtil.txt")+"\r\n"+Read("OFL.txt")));
        Link("Kiểm tra cập nhật WinKit",()=>CheckUpdate(true));
        Link("GitHub Releases",()=>Open("https://github.com/duongfixlap-png/WinKitHB/releases/latest"));
    }
    void ScreenTest(bool keys){
        var w=new Window{Owner=this,Title="Kiểm tra • Esc để đóng",Background=B(white),WindowStyle=WindowStyle.None,WindowState=WindowState.Maximized};
        var t=Txt(keys?"Nhấn phím, bấm chuột hoặc cuộn. Esc để thoát.":"Nhấp chuột để đổi màu. Esc để thoát.",24,ink,true);
        t.HorizontalAlignment=HorizontalAlignment.Center;w.Content=t;
        var colors=new[]{Brushes.Black,Brushes.White,Brushes.Red,Brushes.Lime,Brushes.Blue,Brushes.DimGray};int n=0;
        var hits=new HashSet<string>();
        void Hit(string x){if(keys){hits.Add(x);t.Text="Vừa nhận   "+x+"\n\n"+string.Join("  ",hits)+"\n\nEsc để thoát";}else{t.Text="";w.Background=colors[n++%colors.Length];}}
        w.PreviewKeyDown+=(s,e)=>{if(e.Key==Key.Escape)w.Close();else Hit((e.Key==Key.System?e.SystemKey:e.Key).ToString());};
        w.MouseDown+=(s,e)=>Hit(e.ChangedButton.ToString());w.MouseWheel+=(s,e)=>Hit(e.Delta>0?"Cuộn lên":"Cuộn xuống");w.ShowDialog();
    }
    void ShowText(string title,string text){
        var dialog=new Window{Title=title,Owner=this,Width=635,Height=545,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        dialog.Content=new TextBox{Text=text,IsReadOnly=true,FontSize=14,Padding=new Thickness(18),TextWrapping=TextWrapping.Wrap,VerticalScrollBarVisibility=ScrollBarVisibility.Auto};
        dialog.ShowDialog();
    }
}
}
