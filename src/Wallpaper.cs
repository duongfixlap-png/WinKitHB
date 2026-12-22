#if TECH
using System;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Linq;

namespace HB {
    public static class Wallpaper {
        [ComImport, Guid("C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD")]
        class DesktopWallpaper {}
        [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IDesktopWallpaper {
            void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitor,[MarshalAs(UnmanagedType.LPWStr)] string path);
            void GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitor,[MarshalAs(UnmanagedType.LPWStr)] out string path);
            void GetMonitorDevicePathAt(uint index,[MarshalAs(UnmanagedType.LPWStr)] out string path);
            void GetMonitorDevicePathCount(out uint count);
            void GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitor,IntPtr rect);
            void SetBackgroundColor(uint color);
            void GetBackgroundColor(out uint color);
            void SetPosition(int position);
            void GetPosition(out int position);
        }
        const int Fit=3;
        internal static string SaveImage(int build,string dir){
            if(build<10240)throw new NotSupportedException("Yêu cầu Windows 10 hoặc 11.");
            var name=build>=22000?"HB-Windows-11.png":"HB-Windows-10.png";
            var file=Path.Combine(dir,name);
            Directory.CreateDirectory(dir);
            var tmp=file+"."+Guid.NewGuid().ToString("N")+".tmp";
            try{
                using(var source=typeof(Wallpaper).Assembly.GetManifestResourceStream(name))
                using(var output=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
                    if(source==null)throw new InvalidDataException("Thiếu hình nền "+name);
                    source.CopyTo(output);
                }
                if(!File.Exists(file))File.Move(tmp,file);
                else if(!File.ReadAllBytes(tmp).SequenceEqual(File.ReadAllBytes(file)))File.Replace(tmp,file,null);
                return file;
            }finally{if(File.Exists(tmp))File.Delete(tmp);}
        }
        public static string Apply(int build){
            var dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"MayTinhCuongHB","Wallpapers");
            var file=SaveImage(build,dir);
            var shell=(IDesktopWallpaper)new DesktopWallpaper();
            try{
                shell.SetWallpaper(null,file);
                shell.SetPosition(Fit);
                shell.GetWallpaper(null,out var current);
                if(!string.Equals(current,file,StringComparison.OrdinalIgnoreCase))throw new IOException("Windows chưa xác nhận hình nền HB. Kiểm tra chính sách hình nền.");
                return file;
            }finally{Marshal.FinalReleaseComObject(shell);}
        }
        internal static void TestImages(){
            var dir=Path.Combine(Path.GetTempPath(),"HB-Wallpaper-"+Guid.NewGuid().ToString("N"));
            try{
                foreach(var b in new[]{19045,21999,22000,26100}){
                    var path=SaveImage(b,dir);
                    if(Path.GetFileName(path)!=(b<22000?"HB-Windows-10.png":"HB-Windows-11.png"))throw new Exception("Sai ảnh theo phiên bản");
                    using(var image=System.Drawing.Image.FromFile(path)){
                        if(image.Width<1280||image.Height<720)throw new Exception("Ảnh nền không hợp lệ");
                    }
                }
            }finally{
                foreach(string name in new[]{"HB-Windows-10.png","HB-Windows-11.png"})File.Delete(Path.Combine(dir,name));
                if(Directory.Exists(dir))Directory.Delete(dir);
            }
        }
    }
}
#endif
