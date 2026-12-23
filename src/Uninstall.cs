using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace HB {
partial class MainWindow {
    readonly ArrayList removedApps=new ArrayList();
    string appFilter="";
    static string Val(Hashtable h,string k)=>Convert.ToString(h[k])??"";
    ArrayList Inventory(out string note){
        var req=Request(new Job[0],"inventory");
        var data=new ArrayList();req["Inventory"]=data;
        var events=new ConcurrentQueue<string>();
        var error=RunEngine(req,Control(),events);
        note=string.Join("\n",events.Take(3).Select(s=>s.Substring(4)));
        if(error!=null)note+="\n"+error;
        return data;
    }
    void UninstallView(ArrayList example=null){
        var quick=new HashSet<string>(jobs.Where(j=>j.Id.StartsWith("remove:")).Select(j=>j.Id.Substring(7)),StringComparer.OrdinalIgnoreCase);
        var filters=Add(main,new WrapPanel());
        Add(filters,Txt("Tìm kiếm   ",13,ink,true));
        var search=Add(filters,Field(appFilter,"Tên ứng dụng hoặc nhà phát hành",210));
        var kind=Add(filters,new ComboBox{ItemsSource=new[]{"Tất cả","Phần mềm","Microsoft Store","Ứng dụng cài sẵn","Office"},SelectedIndex=0,Padding=new Thickness(8,5,8,5),Margin=M(0,3,8,3)});
        var sort=Add(filters,new ComboBox{ItemsSource=new[]{"Tên A – Z","Dung lượng lớn nhất","Cài gần đây"},SelectedIndex=0,Padding=new Thickness(8,5,8,5),Margin=M(0,3,8,3)});
        var help=Add(main,Txt(Admin?"Mục “Quyền thường” cần mở WinKit không nâng quyền. Dấu — là thông tin Windows chưa cung cấp.":"Tìm theo tên hoặc nhà phát hành. Dấu — là thông tin Windows chưa cung cấp.",13,grey));
        help.Margin=M(4,7,0,10);
        var actions=Add(main,new WrapPanel{Margin=M(0,0,0,9)});
        var rows=Stack();
        var list=new ScrollViewer{Content=rows,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled,Height=Math.Max(220,(ActualHeight>0?ActualHeight:Height)-348)};
        var status=Add(main,Txt("Đang đọc danh sách ứng dụng…",13,grey,true));
        status.Margin=M(4,0,0,7);
        Add(main,Box(list,white,10,4,true));
        var data=new List<Hashtable>();
        var selected=new HashSet<Hashtable>();
        var interactive=Add(actions,Check("Gỡ có hộp thoại",false,v=>{}));
        interactive.ToolTip="Ưu tiên trình gỡ có giao diện khi gỡ tự động chưa thành công.";
        var restore=Add(footer,Check("Tạo điểm khôi phục",Admin,v=>{}),Dock.Left);
        restore.ToolTip="Cần quyền quản trị. Nếu Windows không tạo được điểm mới, WinKit sẽ dừng trước khi gỡ.";
        bool CanSelect(Hashtable h)=>!(bool)h["Locked"]&&!(Admin&&(bool)h["User"]&&Val(h,"Kind")=="EXE");
        void Begin(bool office){
            var plan=new List<Job>();
            if(restore.IsChecked==true)plan.Add(new Job("removePoint","Tạo điểm khôi phục hệ thống","uninstall"));
            if(office)plan.Add(new Job("officePurge","Gỡ toàn bộ Office Click-to-Run bằng Microsoft ODT","uninstall"));
            else foreach(var h in data.Where(selected.Contains)){
                h["Interactive"]=interactive.IsChecked==true;
                var label=Val(h,"Name")+"   "+Val(h,"Version")+"  ·  "+Val(h,"Kind")+"  ·  "+((bool)h["User"]?"cá nhân":"toàn máy");
                plan.Add(new Job("uninstall:"+plan.Count,"Gỡ "+label,"uninstall"){Target=h});
            }
            Confirm(plan.ToArray(),"install");
        }
        var run=Add(footer,Btn("Gỡ đã chọn",()=>Begin(false),"primary"),Dock.Right);
        run.IsEnabled=false;
        var count=Add(footer,Txt("",13,ink,true));
        void Count(){
            run.IsEnabled=selected.Count>0;
            count.Text="Đã chọn "+selected.Count;
        }
        void Draw(){
            rows.Children.Clear();
            var term=Fold(search.Text.Trim());
            var filtered=data.Where(h=>{
                var type=Val(h,"Kind");var name=Val(h,"Name");
                if(!Fold(name+" "+Val(h,"Vendor")).Contains(term))return false;
                switch(kind.SelectedIndex){
                    case 1:return type!="Store";
                    case 2:return type=="Store";
                    case 3:return quick.Contains(name);
                    case 4:return OfficeName(name);
                    default:return true;
                }
            });
            var ordered=filtered.OrderByDescending(h=>sort.SelectedIndex==1?(long)h["KB"]:0)
                .ThenByDescending(h=>sort.SelectedIndex==2?Val(h,"Date"):"").ThenBy(h=>Val(h,"Name")).ToArray();
            status.Text=ordered.Length+" / "+data.Count+" ứng dụng    ·    Cài sẵn "+data.Count(h=>quick.Contains(Val(h,"Name")))+"    ·    Đã chọn ngoài bộ lọc "+selected.Count(h=>!ordered.Contains(h));
            foreach(var h in ordered){
                var row=new DockPanel{Margin=M(9,7,9,7)};
                var entry=Add(rows,new Border{Child=row,BorderBrush=B(line),BorderThickness=M(0,0,0,1)});
                var cb=Add(row,Check("",selected.Contains(h),v=>{if(v)selected.Add(h);else selected.Remove(h);Count();}));
                cb.IsEnabled=CanSelect(h);
                string type=Val(h,"Kind"),date=Val(h,"Date");
                long kb=(long)h["KB"];
                var stats=Add(row,Stack(),Dock.Right);stats.Width=95;
                Add(stats,Txt(kb<=0?"—":kb>=1048576?(kb/1048576d).ToString("0.##")+" GB":(kb/1024d).ToString("0.#")+" MB",13,ink,true));
                Add(stats,Txt(date==""?"—":date,12,grey));
                var tag=cb.IsEnabled?((bool)h["Auto"]?"Tự động":"Có hộp thoại"):(bool)h["Locked"]?"Chỉ xem":"Quyền thường";
                if(h["Guided"] is true)tag=cb.IsEnabled?"Cần xác nhận":"Gỡ qua Windows";
                var badge=Add(row,Box(Txt(tag,12,ink,true),cb.IsEnabled?pale:wash,6,6),Dock.Right);
                badge.VerticalAlignment=VerticalAlignment.Center;badge.Margin=M(6,0,15);
                var body=Add(row,Stack());
                Add(body,Txt(Val(h,"Name"),14,ink,true));
                Add(body,Txt(string.Join("   ·   ",new[]{type,Val(h,"Version"),Val(h,"Vendor"),(bool)h["User"]?"Cá nhân":"Toàn máy"}.Where(x=>x!="")),12,grey));
                entry.ToolTip=!cb.IsEnabled&&!(bool)h["Locked"]?"Mở WinKit với quyền thường để gỡ ứng dụng cá nhân.":Val(h,"Id");
            }
            Count();list.ScrollToHome();
        }
        Add(filters,Btn("Quét lại",()=>Render("uninstall")));
        Add(actions,Btn("Chọn ứng dụng cài sẵn",()=>{
            search.Text="";kind.SelectedIndex=3;selected.Clear();
            foreach(var h in data.Where(h=>CanSelect(h)&&quick.Contains(Val(h,"Name"))))selected.Add(h);
            Draw();
        },"soft"));
        Add(actions,Btn("Bỏ chọn",()=>{selected.Clear();Draw();}));
        Add(actions,Btn("Gỡ bộ Office cũ",()=>Begin(true)));
        Add(actions,Btn("Mở cài đặt Windows",()=>Open("ms-settings:appsfeatures"))).ToolTip="Mở danh sách ứng dụng trong Windows";
        Add(actions,Btn("Programs and Features",()=>Sys("control.exe","appwiz.cpl")));
        if(removedApps.Count>0)Add(actions,Btn("Quét tệp sót",ReviewRemnants));
        search.TextChanged+=(s,e)=>{appFilter=search.Text;Draw();};
        kind.SelectionChanged+=(s,e)=>Draw();sort.SelectionChanged+=(s,e)=>Draw();
        if(appFilter=="Office"){search.Text="";kind.SelectedIndex=4;}
        filters.IsEnabled=actions.IsEnabled=false;
        async void Load(){
            try{
                string warning="";
                var result=await Task.Run(()=>Inventory(out warning));
                if(!list.IsLoaded)return;
                data.AddRange(result.Cast<Hashtable>());
                Draw();
                if(warning!="")help.Text=warning;
            }catch(Exception e){status.Text="Không đọc được danh sách. "+e.GetBaseException().Message;}
            finally{filters.IsEnabled=actions.IsEnabled=true;}
        }
        if(example!=null){
            data.AddRange(example.Cast<Hashtable>());Draw();filters.IsEnabled=actions.IsEnabled=true;
        }else list.Loaded+=(s,e)=>Load();
    }
    static bool OfficeName(string s)=>new[]{"office","microsoft 365","visio","project","word","excel","powerpoint","outlook"}.Any(x=>s.IndexOf(x,StringComparison.OrdinalIgnoreCase)>=0);
}
}
