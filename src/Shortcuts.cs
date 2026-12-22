using System;
using System.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

namespace HB {
    public static class Shortcuts {
        [ComImport,Guid("00021401-0000-0000-C000-000000000046")]
        class ShellLink {}
        [ComImport,Guid("000214F9-0000-0000-C000-000000000046"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellLinkW {
            void GetPath([Out,MarshalAs(UnmanagedType.LPWStr)] StringBuilder path,int length,IntPtr data,uint flags);
            void GetIDList(out IntPtr pidl);
            void SetIDList(IntPtr pidl);
            void GetDescription(IntPtr text,int length);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetWorkingDirectory(IntPtr dir,int length);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string dir);
            void GetArguments(IntPtr args,int length);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string args);
            void GetHotkey(out short key);
            void SetHotkey(short key);
            void GetShowCmd(out int cmd);
            void SetShowCmd(int cmd);
            void GetIconLocation(IntPtr path,int length,out int index);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string path,int index);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path,uint reserved);
            void Resolve(IntPtr hwnd,uint flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string path);
        }
        public static void Save(string file,string target){
            var link=(IShellLinkW)new ShellLink();
            try{
                link.SetPath(target);
                link.SetWorkingDirectory(Path.GetDirectoryName(target));
                ((IPersistFile)link).Save(file,true);
            }finally{Marshal.FinalReleaseComObject(link);}
            var check=(IShellLinkW)new ShellLink();
            try{
                ((IPersistFile)check).Load(file,0);
                var path=new StringBuilder(32768);
                check.GetPath(path,path.Capacity,IntPtr.Zero,4);
                if(!string.Equals(path.ToString(),target,StringComparison.OrdinalIgnoreCase))
                    throw new IOException("Lối tắt trỏ sai đích • "+file);
            }finally{Marshal.FinalReleaseComObject(check);}
        }
    }
}
