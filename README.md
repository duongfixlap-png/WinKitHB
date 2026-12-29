# WinKit HB

Công cụ tiếng Việt dành cho Máy Tính Cường HB. Bản 1.0 chạy trên Windows 10/11 x64, dùng WPF, .NET Framework 4.8 và Windows PowerShell 5.1.

| Tệp | Cách dùng |
|---|---|
| [WinKitHB.exe](https://github.com/duongfixlap-png/WinKitHB/releases/latest/download/WinKitHB.exe) | Chép vào USB có quyền ghi. Có Setup 1 chạm, cấu hình sẵn, tùy chỉnh và kho bộ cài. |
| [HoTroHB.exe](https://github.com/duongfixlap-png/WinKitHB/releases/latest/download/HoTroHB.exe) | Bản máy khách chạy riêng từng nhóm. Dùng Internet để tải ứng dụng, không tạo kho offline. |

[Phiên bản và mã kiểm tra](https://github.com/duongfixlap-png/WinKitHB/releases/latest) · [Website cửa hàng](https://sualaptopbacninh.com) · 0989 787 794

## Lần chạy đầu

1. Mở bản kỹ thuật viên trên USB. Chọn **Mở với quyền quản trị** bằng đúng tài khoản đang cấu hình. Các mục cá nhân và lối tắt áp dụng cho tài khoản chạy ứng dụng.
2. Chọn cấu hình và rà lại từng nhóm. Với Office, chọn đúng năm, loại giấy phép, kiến trúc và ngôn ngữ. Bỏ chọn phần mềm không có quyền sử dụng. Chỉ cài công cụ điều khiển từ xa khi chủ máy đồng ý.
3. Bấm **Xem lại**. Trong hộp xác nhận có **Chạy thử không thay đổi** để kiểm tra danh sách, không đánh giá được phần cứng hay khả năng tương thích thực tế.
4. Bấm **Xác nhận chạy** để áp dụng. Chương trình tiếp tục sau lỗi độc lập, ghi vào **Nhật ký** và cho phép thử lại. **Dừng sau bước này** không ép đóng tiến trình cài đặt.
5. Khi chọn **Để lại bản máy khách**, WinKit chép HoTroHB.exe vào Programs\MayTinhCuongHB trong LocalAppData, kiểm tra tệp và đích lối tắt trên Desktop bằng Unicode. Có thể chọn khi chạy riêng từng nhóm cài đặt. Nếu thiếu biểu tượng, chọn **Chỉ cài bản khách** trên trang chính. Tên hiển thị **Máy Tính HB** chỉ áp dụng cho tài khoản cục bộ, giữ nguyên đường dẫn hồ sơ và tên máy.
6. Kiểm tra lại kết quả và xuất báo cáo nếu cần. Báo cáo có thể chứa sê-ri và thông tin phần cứng. Không đăng lên kho mã nguồn.

## Bộ font và giao diện

Từ 1.0.0.14, bốn cấu hình mặc định chọn **Hệ thống & bảo mật → Múi giờ và vùng Việt Nam** và **Tự đồng bộ giờ qua Internet**. WinKit đặt múi giờ Hà Nội UTC+7 cho máy, quốc gia Việt Nam và định dạng vi-VN cho tài khoản chạy tool. Ngày hiển thị dd/MM/yyyy, giờ 24 tiếng. Ngôn ngữ giao diện, bàn phím và ngôn ngữ Office giữ nguyên. Đăng nhập lại nếu ứng dụng đang mở vẫn dùng định dạng cũ.

Windows Time thử đồng bộ tối đa ba lần. Trên máy cá nhân, WinKit giữ máy chủ NTP đã cấu hình nếu dùng được và đặt time.windows.com khi chưa có cấu hình NTP. Máy thuộc miền giữ nguồn thời gian của tổ chức. Với cấu hình tùy chỉnh lưu từ bản cũ, chọn thêm đồng bộ giờ rồi lưu lại.

Trong **Hệ thống & bảo mật**, bốn cấu hình có sẵn chọn tắt Cortana khi Windows hỗ trợ chính sách này. Trên Home, WinKit chỉ ẩn nút. Nếu không có Cortana, WinKit ghi nhận và bỏ qua. Windows Search vẫn hoạt động.

Tắt System Restore là tùy chọn riêng, mặc định bỏ chọn. WinKit chỉ gửi yêu cầu cho ổ Windows khi chưa có điểm khôi phục và người dùng xác nhận. Nếu đã có điểm khôi phục hoặc không đọc được danh sách, WinKit không tắt. Bật lại System Restore trước khi chọn tạo điểm khôi phục trong quy trình gỡ ứng dụng.

Từ 1.0.0.12, bốn cấu hình có sẵn hiển thị This PC, Control Panel, Thùng rác, Network và thư mục người dùng. WinKit tạo lối tắt cho Word, Excel, PowerPoint, Chrome, Cốc Cốc, Zalo, EVKey và UltraViewer nếu tìm thấy ứng dụng và chưa có lối tắt cùng tên trên Desktop riêng hoặc chung.

Trong **Hiệu năng**, WinKit yêu cầu mức dữ liệu chẩn đoán thấp nhất mà Windows hỗ trợ và hạn chế ứng dụng Windows chạy nền. Home có thể không áp dụng hết chính sách. Ứng dụng thư và trò chuyện có thể chậm đồng bộ. Các thao tác này không dừng dịch vụ hay tiến trình desktop. Máy thuộc miền được bỏ qua. Kiểm tra BitLocker chỉ đọc trạng thái, không tự thay đổi mã hóa.

Từ 1.0.0.11, Setup 1 chạm tự chọn hình nền cửa hàng theo Windows 10 hoặc 11 và lưu vào %LOCALAPPDATA%\MayTinhCuongHB\Wallpapers. Hai ảnh được nhúng sẵn trong bản kỹ thuật viên. WinKit dùng chế độ vừa màn hình để thông tin ở góc phải không bị cắt. Chạy thử, cập nhật và mở bản hỗ trợ không đổi hình nền.

Setup 1 chạm kiểm tra bộ 849 tệp theo danh mục SHA-256. WinKit tìm Bo_Font_Full cạnh EXE, ở gốc ổ đĩa hoặc thư mục cha. Nếu thiếu thì dùng kho Packages hoặc tải [bộ font HB](https://github.com/duongfixlap-png/WinKitHB/releases/download/v1.0.0.10/Bo_Font_Full.zip). Có 784 nội dung riêng biệt và 65 bản trùng. WinKit giữ tệp Windows cùng tên. Bộ font do cửa hàng cung cấp, giấy phép mã nguồn không áp dụng cho các font.

Các cấu hình mặc định dùng biểu tượng kính lúp, ẩn Widgets, Task View, tắt thông báo bật lên và gợi ý. Có thể bỏ chọn trong Giao diện. WinKit chỉ bỏ ghim ứng dụng đã định danh khi Explorer cung cấp thao tác này. Không xóa toàn bộ thanh tác vụ.

## Kho và giới hạn

- **Kho phần mềm** lưu các gói trong thư mục Packages cạnh bản kỹ thuật viên. Khi cài ứng dụng và thư viện đã chọn, WinKit kiểm tra danh mục GitHub có chữ ký và truy vấn WinGet nếu có. Gói khác loại trình cài cần được kiểm tra riêng. Máy đã có bản cao hơn hoặc không đủ dữ liệu so sánh sẽ giữ nguyên ứng dụng.
- **Cập nhật kho** giữ bộ cài cũ và lưu bản mới riêng dưới tên candidate khi có thay đổi. WinKit kiểm tra phiên bản sau cài rồi mới thay bộ cài cũ nếu so sánh được. Nếu cài mới thất bại và máy chưa có ứng dụng, WinKit có thể thử gói USB hợp lệ trước đó. Không thử lại khi bị hủy, hết thời gian cài hoặc đang chờ khởi động lại. Một số bộ cài vẫn cần Internet. Office, font và driver dùng quy trình riêng.
- Để phát hành riêng danh mục, chạy `.\Catalog.ps1` bằng PowerShell 7, rà soát thay đổi trong assets/packages.json rồi chạy `.\sign.ps1 -CatalogOnly` trên máy giữ khóa. Đẩy assets/packages.json và assets/catalog.hbs lên main. Chỉ dữ liệu đúng chữ ký, đúng mã ứng dụng và cùng loại bộ cài mới được dùng. Khi GitHub không truy cập được, WinKit dùng danh mục tích hợp và các gói xác minh được.
- Bản kỹ thuật viên ghi cấu hình tùy chỉnh vào Config\HB.json. Lựa chọn trong kho tải độc lập với danh sách Setup. Không lưu driver vào USB.
- Khi xác nhận cài Office, người dùng đồng ý điều khoản Microsoft. ISO/IMG Click-to-Run dùng ODT và dữ liệu trên đĩa. Chọn đúng năm, giấy phép Professional Plus, 32/64-bit và ngôn ngữ. Lần đầu cần Internet nếu kho USB thiếu ODT. Office 2016 Volume dùng ISO MSI ProPlus hoặc Standard với cấu hình ứng dụng và ngôn ngữ trên đĩa. Nếu không nhận diện được nguồn, WinKit ghi lỗi và không mở trình cài thủ công. Không cấp bản quyền hay tự kích hoạt.
- eSigner và iTaxViewer cần tệp EXE/MSI chính hãng đã xác minh. Tùy đóng gói mà trình cài có thể hỏi thêm. Noto Sans được tải riêng. VNI, TCVN3 và font khác dùng bộ được phép cài của cửa hàng trong Fonts\VNI, Fonts\TCVN3, Fonts\Custom hoặc thư mục tự chọn.
- Tác vụ driver qua Windows Update cần mạng và dịch vụ Windows Update hoạt động. WinKit lọc firmware và BIOS theo thông tin nhận diện. Với máy in Canon, có thể chọn INF đã giải nén để ưu tiên cài trực tiếp.
- **Máy in** cài sẵn driver LBP2900 / 2900B khi chưa kết nối máy in. WinKit kiểm tra INF đã có trong Windows trước khi tải CAPT 3.30 x64 từ [Canon Việt Nam](https://vn.canon/en/support/0100278201), xác minh gói trong thư mục tạm và kiểm tra lại INF sau khi thêm bằng PnPUtil. Với Canon khác chưa có gói trong Windows, chọn INF máy in chính hãng để cài trước. HP LaserJet Pro M402/M403 (gồm lựa chọn n-dne) và Brother HL-L2320D, HL-L2360D, DCP-L2520D, DCP-L2540DW, MFC-L2700DW tự tải driver in từ Microsoft Update Catalog. Tool kiểm tra SHA-256 và chữ ký catalog trước khi thêm gói. Không cài phần mềm quét. Không lưu driver vào kho USB. Setup 1 chạm chọn sẵn LBP2900 trong bốn cấu hình mặc định. WinKit kiểm tra đăng ký driver x64 với Print Spooler, kể cả khi đã có INF trong kho Windows. Bấm **Xem driver đã cài** để kiểm tra. Máy in chỉ xuất hiện trong Máy in & máy quét khi Windows có hàng đợi in.
- Từ 1.0.0.3, nút **Chạy và tắt UAC** trong Setup 1 chạm lưu cấu hình tắt UAC ở bước cuối trên máy ngoài miền. Cần quyền quản trị và sự đồng ý của chủ máy. Sau khi khởi động lại, ứng dụng của quản trị viên có thể thay đổi hệ thống mà không cần hỏi. Muốn giữ UAC, chạy riêng từng mục. Chạy thử, cập nhật, kiểm tra sau khởi động và bản khách đều không thay đổi UAC.
- Mục bảo mật báo trạng thái BitLocker trên ổ Windows. Chủ máy quyết định việc giải mã trong Windows. Chính sách Windows Update không áp dụng trên Home và máy tham gia miền.
- **Driver và cập nhật → Cài bản vá và driver, gồm cả driver tùy chọn** và bốn cấu hình Setup mặc định đều tải cả driver tùy chọn chưa có trên máy. Driver tùy chọn có thể thay driver hiện tại. WinKit bỏ qua BIOS, firmware và gói nghi chứa firmware. Gói thiếu thông tin nhận diện hoặc cần xác nhận riêng sẽ được ghi trong nhật ký. Mỗi đợt quét tối đa 6 lượt rồi kiểm tra lại. Có thể chuyển Windows Update và BITS từ Tắt sang Thủ công trên máy ngoài miền. Bản vá Windows vẫn loại trừ bản xem trước, bản vá tùy chọn và nâng cấp phiên bản.
- Khi chưa cắm USB, mở **Máy in** để xem trạng thái Canon LBP2900. WinKit kiểm tra đăng ký x64, tệp driver, cấu hình và dữ liệu. Device Manager hiển thị thiết bị và Printers hiển thị hàng đợi. Không tạo cổng giả để hiển thị máy in.
- Bản kỹ thuật viên lưu tiến độ Setup và cập nhật, tự mở lại sau khi khởi động lại và đăng nhập cùng tài khoản. Giữ USB đúng đường dẫn. Có thể cần chấp nhận quyền quản trị. Tối đa 3 lần chạy tiếp, mỗi lượt chờ có hạn 24 giờ. Không lưu mật khẩu. Setup 1 chạm chọn sẵn **Tự khởi động lại** với đếm ngược 60 giây. Bỏ chọn hoặc bấm **Để sau** nếu muốn chủ động khởi động lại.
- Khi chọn cả bản vá và driver trong Setup 1 chạm, WinKit kiểm tra lại sau lần khởi động cuối trước khi bàn giao. Nếu phát hiện thêm gói phù hợp, WinKit chạy thêm một đợt cài rồi quét lại. Chỉ khi hết gói phù hợp, không còn lỗi driver hoặc cập nhật và không chờ khởi động lại, WinKit mới cấu hình **Thông báo trước khi tải** trên Windows Pro trở lên chưa bị quản lý. Dịch vụ Windows Update vẫn hoạt động. Home và máy có chính sách bên ngoài giữ nguyên chế độ cập nhật. Các nút đổi chính sách riêng chỉ áp dụng khi chạy từ Hệ thống & bảo mật.
- Tác vụ thay đổi hệ thống cần kiểm thử trước trên máy dự phòng và sao lưu dữ liệu quan trọng. Phiên bản này chưa được kiểm chứng end-to-end trên mọi bản Windows, bản Office hoặc máy in thật.

## Cập nhật

Cả hai bản tự kiểm tra GitHub Releases khi mở. Nếu có bản mới, chương trình kiểm tra chữ ký RSA/SHA-256 của gói cập nhật, phiên bản và đúng loại ứng dụng rồi thay tệp và mở lại. Mất mạng không chặn công cụ cục bộ. Từ 1.0.0.9, nếu đã thao tác trong lúc kiểm tra, bản mới tải xong sẽ được áp dụng khi đóng WinKit. Mỗi lần cập nhật dùng tên dự phòng riêng. Tệp .previous cũ không chặn cập nhật. Khi có lỗi, xem Nhật ký hoặc vào **Tiện ích & kiểm tra → Kiểm tra cập nhật WinKit**. Tệp EXE cần nằm trong thư mục ghi được. Chữ ký của gói cập nhật không phải chứng chỉ Windows Authenticode. Windows có thể cảnh báo về nhà phát hành chưa xác minh.

Ứng dụng không nhúng thông tin đăng nhập GitHub. Máy khách chỉ yêu cầu thông tin bản phát hành và tệp đã ký tương ứng. Các trình cài ứng dụng và công cụ Windows kết nối tới nguồn riêng của chúng.

## Ứng dụng khởi động cùng Windows

Bốn cấu hình Setup có sẵn đều chọn **Hiệu năng → Giữ EVKey, tắt ứng dụng khởi động không cần thiết**. Với cấu hình tùy chỉnh đã lưu trước 1.0.0.8, chọn thêm mục này rồi lưu lại. Bản khách chạy riêng trong Hiệu năng. Việc mở hay cập nhật WinKit không tự thay đổi Startup.

Sau khi cài phần mềm, WinKit giữ EVKey và tắt tự mở các ứng dụng phổ biến nhận diện được như Zalo, Teams, trình duyệt, OneDrive và Google Drive. Mở ứng dụng đồng bộ thủ công khi cần. Phạm vi gồm Run, Run32, thư mục Startup và một số tác vụ khởi động của ứng dụng Store. Mục dùng chung có thể ảnh hưởng các tài khoản khác. WinKit giữ lại mục chưa nhận diện và không sửa dịch vụ hay lịch tác vụ.

Chọn **Rà soát ứng dụng khởi động** để xem trạng thái. **Khôi phục mục đã tắt** chỉ hoàn tác các trạng thái WinKit đã tắt và còn khớp bản ghi. Thay đổi có hiệu lực từ lần đăng nhập sau. Ứng dụng có thể tạo lại mục khởi động khi cập nhật.

## Gỡ ứng dụng trên hai phiên bản

Mở **Gỡ ứng dụng** ở thanh bên. WinKit đọc danh sách phần mềm Windows đã đăng ký và gói Store của người dùng hiện tại. Tìm theo tên hoặc nhà phát hành, sắp xếp theo tên, dung lượng ước tính hoặc ngày cài nếu có. **Chọn ứng dụng cài sẵn** đánh dấu các gói thuộc danh sách trong Dọn dẹp. Kiểm tra cả những mục đã chọn nằm ngoài bộ lọc trước khi xác nhận.

- MSI, gói Store có thể gỡ và EXE có lệnh gỡ im lặng hỗ trợ tự động. Các trình gỡ khác có thể hỏi thêm. Mở WinKit bằng quyền thường cho EXE cá nhân. Dùng **Mở cài đặt Windows** nếu bộ gỡ không hỗ trợ.
- Với **360 Total Security**, xác nhận trong trình gỡ của hãng, khởi động lại và quét lại. Nếu thiếu lệnh gỡ có giao diện, bấm **Programs and Features** và chọn 360 theo [hướng dẫn của hãng](https://www.360totalsecurity.com/en/support/how-to/uninstall/).
- Chọn **Gỡ có hộp thoại** nếu muốn dùng lệnh gỡ thông thường do nhà phát hành cung cấp. Sau khi trình gỡ thoát, WinKit chờ tối đa 20 giây và kiểm tra mục gỡ, các tệp chương trình nhận diện được và bản cài trùng tên trong phạm vi máy và tài khoản hiện tại. Nếu còn tệp, xem đường dẫn trong Nhật ký. **Quét lại ứng dụng** để kiểm tra danh sách mới. WinKit không tự xóa bản cài khác hoặc thư mục dữ liệu cá nhân.
- Khi có quyền quản trị, WinKit chọn sẵn tạo điểm khôi phục. Nếu Windows từ chối tạo điểm mới, cả lượt gỡ dừng lại. Điểm khôi phục không thay thế bản sao dữ liệu cá nhân.
- Sau khi gỡ phần mềm desktop, bấm **Quét tệp sót** trong cùng phiên. Chỉ xem xét tệp .log, .tmp, .cache trong thư mục AppData trùng tên ứng dụng và khóa HKCU theo nhà phát hành và tên ứng dụng không có khóa con. Danh sách ban đầu không chọn mục nào. Chỉ xóa mục đã kiểm tra vì thao tác này là vĩnh viễn.
- Trước khi cài Office, đóng các tài liệu và chọn **Gỡ Office cũ trước khi cài**. Chọn riêng bản MSI trong danh sách. **Gỡ bộ Office cũ** dùng Microsoft ODT để gỡ toàn bộ Click-to-Run, kể cả Project và Visio. Khi hoàn tất, bấm **Cài Office** để chọn bản mới. Setup 1 chạm không tự chạy quy trình gỡ này.

## Phát triển và phát hành

Máy dựng cần Windows x64, Windows PowerShell 5.1, PowerShell 7 và .NET SDK 8 hoặc mới hơn. Chạy trong thư mục mã nguồn.

```powershell
.\build.ps1
powershell.exe -NoProfile -File .\tests\Plans.ps1
powershell.exe -NoProfile -File .\tests\OfficeMedia.ps1
powershell.exe -NoProfile -File .\tests\Setup.ps1
powershell.exe -NoProfile -File .\tests\Desktop.ps1
powershell.exe -NoProfile -File .\tests\Region.ps1
powershell.exe -NoProfile -File .\tests\Startup.ps1
powershell.exe -NoProfile -File .\tests\Updates.ps1
powershell.exe -NoProfile -File .\tests\Delivery.ps1 -Online
powershell.exe -NoProfile -File .\tests\Uninstall.ps1
powershell.exe -NoProfile -File .\tests\Remnants.ps1
powershell.exe -NoProfile -File .\tests\Canon.ps1 -Online
powershell.exe -NoProfile -File .\tests\Smoke.ps1
```

Tệp đầu ra trong thư mục Release cạnh thư mục mã nguồn. Plans dùng các trình cài giả. Smoke tải thử 5 gói vào obj, không cài đặt. Tham số --verify của mỗi EXE chỉ kiểm tra giao diện và kế hoạch. --verify --readonly chạy thêm các kiểm tra chỉ đọc. --verify --online-test đối chiếu tệp cục bộ với gói cập nhật đang phát hành.

Khi phát hành, tăng AssemblyVersion trong src/Program.cs và kiểm tra thay đổi danh mục. Trên máy giữ khóa chạy .\release.ps1 để dựng, ký, kiểm tra và tạo SHA256SUMS.txt. Sau khi đẩy main, dùng .\release.ps1 -Publish với GitHub CLI đã đăng nhập để phát hành cả hai phiên bản. Chỉ bản phát hành có version.txt và đúng gói .hbupdate được ứng dụng nhận. Commit riêng lẻ không tự cập nhật máy khách.

Khóa riêng được Windows DPAPI bảo vệ theo tài khoản máy phát hành. Không đưa khóa lên Git. Bản dựng công khai chỉ chứa khóa công khai. Không thay khóa khi đã có máy khách dùng khóa cũ mà chưa lập kế hoạch chuyển đổi.

## Ghi công

Giao diện và bộ điều phối riêng của HB sử dụng một số cấu hình registry và dữ liệu ứng dụng từ [WinUtil](https://github.com/ChrisTitusTech/winutil/tree/aae45786e58737aa1eb8d6694d20100178a07895), theo [MIT](assets/LICENSE-WinUtil.txt). Thông tin gói từ WinGet, EVKey của tác giả Lâm Quang Minh và nguồn nhà phát hành. [Noto Sans](assets/OFL.txt) theo SIL OFL. Các ứng dụng, font và driver của bên thứ ba chịu điều khoản riêng.
