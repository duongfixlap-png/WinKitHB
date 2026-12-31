#if TECH
using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Web.Script.Serialization;

namespace HB {
internal sealed class Transfer {
    public class Entry { public string name,hash; public long size; public bool folder; }
    public class Record { public string id; public List<Entry> files=new List<Entry>(); }
    readonly CancellationToken token;
    readonly Action<string> notify;
    readonly JavaScriptSerializer json=new JavaScriptSerializer{MaxJsonLength=64000000};
    public Transfer(CancellationToken t,Action<string> n){token=t;notify=n;}
    static string Full(string path){
        if(string.IsNullOrWhiteSpace(path)||!Path.IsPathRooted(path)||path.StartsWith(@"\\?")||path.StartsWith(@"\\.")||path.Substring(2).Contains(":"))throw new IOException("Đường dẫn không hợp lệ");
        return Path.GetFullPath(path);
    }
    static string Under(string root,string part){
        if(string.IsNullOrWhiteSpace(part)||part.Contains("/")||part.Contains(":")||Path.IsPathRooted(part)||part.Split('\\').Any(x=>x.TrimEnd(' ','.')!=x||x.Length==0||x.IndexOfAny(Path.GetInvalidFileNameChars())>=0))throw new IOException("Tên tệp không an toàn");
        var p=Full(Path.Combine(root,part));
        if(!p.StartsWith(root.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase))throw new IOException("Ngoài thư mục đích");
        return p;
    }
    static FileAttributes Inspect(string path){
        var a=File.GetAttributes(path);
        if(((int)a & (0x400|0x1000|0x4000|0x40000|0x400000))!=0)throw new IOException("Liên kết, EFS hoặc tệp đám mây chưa tải • "+path);
        return a;
    }
    public static void SafeFolder(string path){Guard(Full(path));}
    static void Guard(string p){
        for(var d=new DirectoryInfo(p);d!=null;d=d.Parent)Inspect(d.FullName);
    }
    string Digest(Stream input,Stream output=null){
        using(var h=SHA256.Create()){
            var b=new byte[1024*512];int n;
            while((n=input.Read(b,0,b.Length))>0){
                token.ThrowIfCancellationRequested();
                if(output!=null)output.Write(b,0,n);
                h.TransformBlock(b,0,n,null,0);
            }
            h.TransformFinalBlock(b,0,0);
            return BitConverter.ToString(h.Hash).Replace("-","");
        }
    }
    string ReadHash(string path){using(var f=File.OpenRead(path))return Digest(f);}
    void Scan(string src,string relative,Record r){
        token.ThrowIfCancellationRequested();
        var dir=(Inspect(src)&FileAttributes.Directory)!=0;
        r.files.Add(new Entry{name=relative,folder=dir,size=dir?0:new FileInfo(src).Length});
        if(dir)foreach(var c in Directory.EnumerateFileSystemEntries(src))Scan(c,Path.Combine(relative,Path.GetFileName(c)),r);
    }
    public Record Verify(string path){
        Guard(path);
        var m=Under(path,"HB.json");Inspect(m);
        if(new FileInfo(m).Length>64000000)throw new IOException("Danh sách quá lớn");
        var r=json.Deserialize<Record>(File.ReadAllText(m));
        if(r.id!=new DirectoryInfo(path).Name||!r.files.Any(f=>!f.folder))throw new IOException("Mã ca hoặc danh sách không hợp lệ");
        var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach(var e in r.files){
            token.ThrowIfCancellationRequested();
            var p=Under(path,e.name);Guard(p);
            if(e.name.Equals("HB.json",StringComparison.OrdinalIgnoreCase)||!seen.Add(p)||e.folder!=Directory.Exists(p)||(!e.folder&&(new FileInfo(p).Length!=e.size||ReadHash(p)!=e.hash)))throw new IOException("Sai bản sao • "+p);
        }
        return r;
    }
    public void TrialRestore(string root,Record verified){
        var sample=verified.files.Where(x=>!x.folder&&x.size>0).OrderBy(x=>x.size).FirstOrDefault();
        if(sample==null)throw new IOException("Không có tệp chứa dữ liệu để thử phục hồi.");
        var src=Under(root,sample.name);
        Guard(src);
        string temp=Under(root,"HB-Restore-"+Guid.NewGuid().ToString("N")+".tmp");
        using(var stream=new FileStream(temp,FileMode.CreateNew,FileAccess.ReadWrite,FileShare.None,65536,FileOptions.DeleteOnClose)){
            using(var input=File.OpenRead(src)){
                if(Digest(input,stream)!=sample.hash)throw new IOException("Sai tệp nguồn trong bản sao.");
            }
            stream.Flush(true);stream.Position=0;
            if(stream.Length!=sample.size||Digest(stream)!=sample.hash)throw new IOException("Phục hồi thử thất bại.");
        }
    }
    public void CompareSources(Record r,string[] sources){
        var actual=new Record();
        foreach(var path in sources){
            Guard(path);Scan(path,Path.GetFileName(path.TrimEnd('\\')),actual);
        }
        var expected=r.files.ToDictionary(x=>x.name,StringComparer.OrdinalIgnoreCase);
        if(actual.files.Count!=expected.Count)throw new IOException("Số tệp hoặc thư mục nguồn đã thay đổi.");
        var roots=sources.ToDictionary(x=>Path.GetFileName(x.TrimEnd('\\')),StringComparer.OrdinalIgnoreCase);
        foreach(var entry in actual.files){
            token.ThrowIfCancellationRequested();
            Entry saved;
            if(!expected.TryGetValue(entry.name,out saved)||entry.folder!=saved.folder||entry.size!=saved.size)throw new IOException("Nguồn đã thay đổi • "+entry.name);
            if(entry.folder)continue;
            var parts=entry.name.Split(new[]{'\\'},2);
            var src=parts.Length==1?roots[parts[0]]:Under(roots[parts[0]],parts[1]);
            Guard(src);
            if(ReadHash(src)!=saved.hash)throw new IOException("Nội dung nguồn đã thay đổi • "+src);
        }
    }
    public string Run(string[] sources,string target,bool restore=false){
        token.ThrowIfCancellationRequested();
        target=Full(target); Guard(target);
        var map=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        var r=new Record();notify("Đang kiểm kê dữ liệu…");
        foreach(var input in sources){
            var s=Full(input);Guard(s);
            if((target.TrimEnd('\\')+"\\").StartsWith(s.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase))throw new IOException("Đích trùng hoặc nằm trong nguồn.");
            if(restore){r=Verify(s);break;}
            var name=Path.GetFileName(s.TrimEnd('\\'));
            if(name.Length==0||name.Equals("HB.json",StringComparison.OrdinalIgnoreCase)||map.ContainsKey(name))throw new IOException("Chọn thư mục con có tên riêng • "+s);
            map.Add(name,s); Scan(s,name,r);
        }
        long total=r.files.Sum(x=>x.size);
        if(!r.files.Any(f=>!f.folder))throw new IOException("Không có tệp để chép");
        if(!target.StartsWith(@"\\" )&&new DriveInfo(Path.GetPathRoot(target)).AvailableFreeSpace<total)throw new IOException("Không đủ dung lượng đích");
        r.id=(restore?"KhoiPhuc-":"HB-")+DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Guid.NewGuid().ToString("N").Substring(0,10);
        var dest=Under(target,r.id);
        if(Directory.Exists(dest))throw new IOException("Trùng mã ca");
        Directory.CreateDirectory(dest);
        try{
            int i=0,count=r.files.Count(x=>!x.folder);
            foreach(var e in r.files){
                token.ThrowIfCancellationRequested();
                string p=Under(dest,e.name);
                Guard(Path.GetDirectoryName(p));
                if(e.folder){Directory.CreateDirectory(p);continue;}
                var parts=e.name.Split(new[]{'\\'},2);
                var src=restore?Under(sources[0],e.name):parts.Length==1?map[parts[0]]:Under(map[parts[0]],parts[1]);
                Guard(src);
                notify("Đang chép và xác minh "+(++i)+" / "+count+"   ·   "+e.name);
                using(var a=File.OpenRead(src)){
                    if(a.Length!=e.size)throw new IOException("Nguồn đã thay đổi • "+src);
                    string hash;
                    using(var b=new FileStream(p,FileMode.CreateNew,FileAccess.Write,FileShare.None)){hash=Digest(a,b);b.Flush(true);}
                    if((restore&&hash!=e.hash)||ReadHash(p)!=hash)throw new IOException("Sai SHA-256 • "+src);
                    e.hash=hash;
                    File.SetLastWriteTimeUtc(p,File.GetLastWriteTimeUtc(src));
                }
            }
            token.ThrowIfCancellationRequested();
            if(!restore){notify("Đang kiểm tra lại thay đổi tại nguồn…");CompareSources(r,sources);}
            var manifest=json.Serialize(r);
            if(Encoding.UTF8.GetByteCount(manifest)>63999990)throw new IOException("Danh sách vượt giới hạn. Chia thành nhiều ca.");
            var temp=Under(dest,Guid.NewGuid().ToString("N")+".tmp");
            using(var f=new StreamWriter(new FileStream(temp,FileMode.CreateNew),Encoding.UTF8))f.Write(manifest);
            token.ThrowIfCancellationRequested();
            File.Move(temp,Under(dest,"HB.json"));
            return dest;
        }catch(Exception ex){throw new IOException("Chưa hoàn tất • "+dest+Environment.NewLine+ex.Message,ex);}
    }
}
}
#endif
