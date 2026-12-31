# WinKit HB Studio 2.0.0.2

Bản thử nghiệm kỹ thuật viên, tách khỏi kênh phát hành 1.x. Chưa dùng cho máy khách. Windows Setup có thể thay đổi máy thật ngay khi bắt đầu giai đoạn cài. Không chạy thử bằng cách bấm cài trên máy đang làm việc.

## Mở ứng dụng

Chạy build.ps1 bằng PowerShell 7 trên Windows x64. Kết quả mặc định ở thư mục Studio bên cạnh kho mã. Dùng WinKitHB.exe với quyền quản trị. HoTroHB không chứa mã cài Windows, tạo phân vùng hoặc Copy.

## Cài từ Windows đang chạy

1. Chọn ISO Windows 10 hoặc 11 x64 gốc Microsoft. Đối chiếu mã SHA-256 độc lập của đúng tệp trước khi đồng ý điều khoản phần mềm. Chữ ký setup.exe không xác thực toàn bộ ISO. Chọn phiên bản theo tên và giấy phép, không cố định chỉ mục. WIM hoặc ESD rời chỉ dùng để xuất một ảnh WIM.
2. Chọn cài sạch hoặc giữ ứng dụng. Cài sạch loại bỏ ứng dụng và dữ liệu của Windows hiện tại. Không chuyển qua lại tự động giữa hai chế độ. Nếu máy cần driver lưu trữ, có thể chọn một INF SCSIAdapter chính hãng trong thư mục riêng chứa tệp CAT có chữ ký. Không hỗ trợ BIOS, firmware hoặc gói driver tổng hợp.
3. Đóng ứng dụng đang ghi dữ liệu. Trong Copy dữ liệu chọn các tệp và thư mục cần giữ, gồm cả các tài khoản khác, thư mục chuyển hướng, dữ liệu kế toán, thư điện tử, Zalo, OneDrive và tệp ngoài hồ sơ. Chép riêng từng hồ sơ nếu trùng tên. Mở thư mục kết quả và thử phục hồi sang thư mục mới. Nhấn Kiểm tra để cài Windows trên ca gốc. Nếu đã thử phục hồi, chọn lại thư mục gốc bằng Kiểm tra bản sao. Chỉ nhận bản sao vừa tạo trong cùng phiên, có dữ liệu từ ổ Windows và nằm trên ổ vật lý độc lập.
4. Dùng ổ NTFS riêng, đủ chỗ trống, được bảo quản an toàn. Không dùng USB phần mềm chung để lưu dữ liệu khách. WinKit nhận ổ sao lưu GPT có GUID hoặc MBR có mã ổ, serial, chữ ký đĩa và vị trí phân vùng. Không tạo WindowsImageBackup nếu thư mục đó đã tồn tại. Không xóa bản sao cũ. Phân vùng Windows cần còn ít nhất 32 GB trống. Cài sạch yêu cầu xác nhận đã giải mã. Không tự động giải mã ở bước này.
5. Quét tương thích theo chế độ đã chọn. Chỉ mã 0xC1900210 cho phép đi tiếp. Khi cài sạch, WinKit yêu cầu Windows Backup tạo ảnh mới bằng VSS, gồm ổ Windows và các volume thiết yếu. Gắn ảnh lớn nhất chỉ đọc đối chiếu hai tệp hệ thống rồi ghi nhận SHA-256 của các VHD/VHDX trong bộ. Nếu máy không có wbadmin, không đọc được ảnh, thiếu chỗ hoặc không xác minh được định danh thì dừng. Đây chưa phải phép thử phục hồi toàn hệ thống. Cần phương tiện cứu hộ và ảnh phục hồi đã thử độc lập.
6. Kiểm tra đúng ổ, mã ca và ứng dụng đã đóng. Nhập xác nhận theo màn hình. Kết quả quét có hiệu lực tối đa hai giờ trong phiên. Công cụ kiểm tra lại ISO, bố cục ổ, driver, bản sao, tệp nguồn đã chọn và ảnh hệ thống khi cài sạch. Quá trình quét, chụp ảnh và so sánh có thể mất nhiều thời gian. Không sửa tệp trong lúc chạy.
7. Windows Setup chạy /Auto Clean hoặc /Auto Upgrade với /Quiet, /DynamicUpdate Disable, /NoReboot. Chỉ khi chuẩn bị trả mã 0 mới hiện nút khởi động lại. Sau bước này, khởi động lại từ bên ngoài WinKit cũng có thể tiếp tục cài. Không chuyển sang cài sạch khi giữ ứng dụng thất bại. Không bỏ qua cảnh báo tương thích. Windows Setup tự quản lý các giai đoạn ngoại tuyến, có thể yêu cầu hoàn tất OOBE. WinKit chưa tự chạy Setup 1 chạm hay tự khôi phục dữ liệu sau cài mới.

[Tham số Windows Setup](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/windows-setup-command-line-options?view=windows-11) và [Windows Backup](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/wbadmin-start-backup) mô tả hai công cụ hệ thống.

## SSD mới

Chỉ chọn ổ RAW SATA hoặc NVMe nội bộ từ 64 GB có đủ định danh. Xác nhận mã ISO và số sê-ri ổ trước khi bắt đầu. Đọc toàn bộ ổ, dừng nếu có byte khác 0 hoặc không đọc đủ. Không xóa bảng phân vùng cũ, không ghi nếu đã có phân vùng. Nếu đủ điều kiện, tạo GPT, EFI, MSR, Windows, Recovery, bung ảnh, cấu hình [BCDBoot với /s](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/bcdboot-command-line-options-techref-di?view=windows-11) và WinRE trên SSD mới. Chỉ dành cho UEFI. Không tự đổi thứ tự boot. Khi ghi bị gián đoạn, không khởi động lại thao tác tạo phân vùng. Phải kiểm tra tình trạng ổ trước.

### Nếu BCDBoot trả mã 183 trên SSD mới

Đừng chia hoặc định dạng lại ổ. Nếu WinKit đã tạo HB-BOOT.cmd ở gốc phân vùng Windows mới, tắt máy, chỉ nối SSD mới và bộ cài gốc. Khởi động WinPE từ bộ cài, mở cửa sổ lệnh, nhận diện phân vùng Windows bằng thư mục Windows và HB-BOOT.cmd. Không mặc định chữ ổ C. Chỉ chạy bản HB-BOOT.cmd do ca hiện tại tạo trên ổ này. Kiểm tra lại ba ký tự ổ đĩa hiện ra trước khi xác nhận BOOT. Công cụ dò các tệp đánh dấu trùng mã ca, yêu cầu WinPE, tạo lại BCD, kiểm tra bootloader, cấu hình WinRE và đặt loại EFI cùng Recovery trên hai vùng mới. Nếu thiếu mốc, trùng mốc hoặc lỗi, dừng để kiểm tra. Chưa kiểm chứng trọn kịch bản tự động này trong PE.

Trong máy ảo thử nghiệm, Windows 10 Pro được bung từ ISO vào ổ VHDX mới. BCDBoot trên máy chủ trả 183. Khi chạy trực tiếp trong WinPE, BCDBoot và REAgentC thành công và BCD chỉ đúng tệp winload.efi. Đã kiểm tra riêng bước chuyển loại hai phân vùng bằng PowerShell trên chính VHDX đó. Đây là xử lý thủ công tại bước lỗi, chưa chứng minh toàn bộ luồng tự động.

## Giới hạn dữ liệu

HB.json ghi các tệp, thư mục, kích thước và SHA-256 luồng chính. Bản sao tệp không lưu ACL, luồng NTFS phụ, mật khẩu hoặc phiên đăng nhập theo cơ chế riêng. Dừng khi gặp liên kết, EFS, tệp khóa không đọc được hoặc dữ liệu đám mây chưa tải. Khi lỗi giữ thư mục dở và không tạo HB.json hoàn tất. Mỗi ca dùng thư mục mới. Sau khi chép, đọc lại các tệp nguồn. Kiểm tra trước cài có thử ghi và đọc lại tệp nhỏ nhất có nội dung. Không có bước này thay thế việc xác nhận đủ dữ liệu, bao gồm dữ liệu ngoài danh sách. Tệp có thể thay đổi sau lần đọc cuối. Ảnh Windows Backup có thể có loại trừ của hệ thống. Không có bảo đảm khôi phục nếu hỏng phần cứng hoặc mất điện. Bản sao cũ chỉ dùng để phục hồi. Không đọc hồ sơ từ nguồn không tin cậy.

## Kiểm thử

Hai bản EXE hỗ trợ --verify --readonly --render. Chạy tests\AutoInstall.ps1, StudioLayout.ps1, StudioMedia.ps1, StudioIso.ps1, StudioVhd.ps1 và NewDisk.ps1 bằng Windows PowerShell quản trị. Mô phỏng không gọi Windows Setup thật. Hai bài VHDX tạo ổ ảo mới chỉ cho thử nghiệm và tự tháo sau khi chạy. tests\WindowsImageLab.ps1 nhận -Iso, -ExpectedHash và -Index. Bài này chỉ triển khai ảnh vào tệp VHDX mới 72 GB dưới obj, không nhận số ổ đích. Giữ tệp để thử máy ảo UEFI độc lập. Không đưa bộ cài, ảnh ổ hoặc báo cáo khách lên GitHub.

Trước phát hành cần thử nâng cấp và cài sạch trực tiếp trong máy ảo có tệp đối chứng, thử phục hồi Windows Backup, nhiều ổ, BitLocker, lỗi nguồn và driver, boot độc lập và kiểm tra sau OOBE.
