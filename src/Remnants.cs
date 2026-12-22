using Microsoft.Win32;
using System;
using System.Linq;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Windows;
using System.Windows.Controls;

namespace HB {
partial class MainWindow {
    sealed class Remnant {
        internal string Label;
        internal Action Delete;
    }
    static bool SafeName(string s)=>s.Length>=3&&s.Length<=120&&s.Trim()==s&&!s.EndsWith(".")&&s.IndexOfAny(Path.GetInvalidFileNameChars())<0&&
        !new[]{"Microsoft","Windows","Software","Programs","Temp","System","Packages","Documents","Common","Local","Roaming","Microsoft Corporation"}.Contains(s,StringComparer.OrdinalIgnoreCase);
    static bool Regular(string path){
        for(var current=path;!string.IsNullOrEmpty(current);current=Path.GetDirectoryName(current)){
            if((File.GetAttributes(current)&FileAttributes.ReparsePoint)!=0)return false;
        }
        return true;
    }
    static IEnumerable<Remnant> FilesFor(string root,string publisher,string name){
        if(!SafeName(name)||!Path.IsPathRooted(root)||root.StartsWith(@"\\"))yield break;
        var dirs=new List<string>{Path.Combine(root,name)};
        if(SafeName(publisher))dirs.Add(Path.Combine(root,publisher,name));
        foreach(var dir in dirs.SelectMany(x=>new[]{x,Path.Combine(x,"Logs"),Path.Combine(x,"Cache")})){
            if(!Directory.Exists(dir)||!Regular(dir))continue;
            foreach(var path in Directory.EnumerateFiles(dir).Take(500)){
                if(!new[]{".log",".tmp",".cache"}.Contains(Path.GetExtension(path),StringComparer.OrdinalIgnoreCase)||!Regular(path))continue;
                var stamp=File.GetLastWriteTimeUtc(path);
                yield return new Remnant{Label=path,Delete=()=>{
                    if(!Regular(path)||File.GetLastWriteTimeUtc(path)!=stamp)throw new IOException("Tệp đã thay đổi.");
                    File.Delete(path);
                }};
            }
        }
    }
    static Remnant SettingsFor(RegistryKey hive,string publisher,string name){
        if(!SafeName(publisher)||!SafeName(name))return null;
        var sub=@"Software\"+publisher+@"\"+name;
        using(var key=hive.OpenSubKey(sub)){
            if(key==null||key.SubKeyCount!=0)return null;
            var values=key.GetValueNames().OrderBy(n=>n).ToArray();
            if(values.Length>30)return null;
            return new Remnant{Label=hive.Name+@"\"+sub+"  ·  "+values.Length+" giá trị",Delete=()=>{
                using(var check=hive.OpenSubKey(sub)){
                    if(check==null||check.SubKeyCount!=0||!values.SequenceEqual(check.GetValueNames().OrderBy(n=>n)))throw new IOException("Khóa đã thay đổi.");
                }
                hive.DeleteSubKey(sub);
            }};
        }
    }
    void ReviewRemnants(){
        var results=new List<Remnant>();
        var inventory=Inventory(out var warning);
        if(inventory.Count==0||!string.IsNullOrEmpty(warning)){
            Alert("Chưa xác minh được danh sách ứng dụng. Hãy quét lại trước khi dọn.\n"+warning);return;
        }
        var installed=new HashSet<string>(inventory.Cast<Hashtable>().Select(h=>Val(h,"Name")),StringComparer.OrdinalIgnoreCase);
        foreach(Hashtable item in removedApps){
            string name=Val(item,"Name"),publisher=Val(item,"Vendor");
            if(installed.Contains(name))continue;
            try{
                if(Registry.GetValue(Val(item,"Path").Replace("HKLM:","HKEY_LOCAL_MACHINE").Replace("HKCU:","HKEY_CURRENT_USER"),"DisplayName",null)!=null)continue;
                var key=SettingsFor(Registry.CurrentUser,publisher,name);
                if(key!=null)results.Add(key);
                foreach(var root in new[]{Environment.SpecialFolder.LocalApplicationData,Environment.SpecialFolder.ApplicationData})
                    results.AddRange(FilesFor(Environment.GetFolderPath(root),publisher,name));
            }catch(Exception e){Note(name+" · "+e.Message);}
        }
        if(results.Count==0){Alert("Không tìm thấy tệp tạm hoặc khóa Registry phù hợp trong hồ sơ hiện tại.");return;}
        var dlg=new Window{Title="Kiểm tra dữ liệu còn sót",Owner=this,Width=Math.Min(780,ActualWidth),Height=Math.Min(550,ActualHeight),Background=B(wash),WindowStartupLocation=WindowStartupLocation.CenterOwner};
        var pane=new DockPanel{Margin=new Thickness(18)};dlg.Content=pane;
        Add(pane,Txt("Chọn từng mục muốn xóa vĩnh viễn. Khóa Registry có thể chứa thiết lập cá nhân hoặc được ứng dụng khác dùng chung.",14,ink,true),Dock.Top).Margin=M(0,0,0,14);
        var picked=new HashSet<Remnant>();
        var controls=Add(pane,Stack(true),Dock.Bottom);controls.Margin=M(0,12);
        var remove=Add(controls,Btn("Xóa đã chọn",()=>{if(Ask("Xóa vĩnh viễn "+picked.Count+" mục đã đánh dấu?"))dlg.DialogResult=true;},"primary"));
        remove.IsEnabled=false;
        Add(controls,Btn("Đóng",()=>dlg.Close()));
        var items=Stack();Add(pane,new ScrollViewer{Content=items,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled});
        foreach(var r in results.GroupBy(x=>x.Label,StringComparer.OrdinalIgnoreCase).Select(g=>g.First())){
            Add(items,Check(r.Label,false,v=>{if(v)picked.Add(r);else picked.Remove(r);remove.IsEnabled=picked.Count>0;}));
        }
        if(dlg.ShowDialog()!=true)return;
        int done=0;
        foreach(var r in picked){
            try{r.Delete();done++;Note("Đã xóa "+r.Label);}
            catch(Exception e){Note("Không xóa được "+r.Label+" · "+e.Message);}
        }
        Alert("Đã xóa "+done+" / "+picked.Count+" mục. Chi tiết trong Nhật ký.");
    }
}
}
