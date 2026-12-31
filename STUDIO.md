# WinKit HB Studio 2.0.0.1

Bản thử nghiệm cho kỹ thuật viên. Giữ nguyên kênh phát hành 1.x. Không dùng bản thử nghiệm để bàn giao máy khách.

## Chạy thử

Chạy build.ps1 trong PowerShell 7 trên Windows x64. Mở Studio\WinKitHB.exe ở thư mục bên cạnh kho mã. Các mục cài phần mềm, Setup 1 chạm, sửa lỗi, gỡ ứng dụng và cài sửa chữa có thể thay đổi máy thật. Chỉ thử trong môi trường kiểm thử. Bản hỗ trợ khách không chứa giao diện Studio, tập lệnh triển khai hay Copy.

### Copy dữ liệu

Chọn tệp, thư mục, các thư mục cá nhân hoặc đường dẫn mạng. Xem lại danh sách, đặc biệt thư mục chuyển hướng, dữ liệu ngoài hồ sơ, Zalo và dữ liệu đám mây. Chép riêng từng người dùng. Hai nguồn trùng tên cần tách ca. Kết quả ở thư mục mới với mã ca riêng. Chọn chính thư mục này trong chế độ Khôi phục và chọn nơi đến. Nên thử mở dữ liệu đã phục hồi trước khi quyết định cài lại.

HB.json liệt kê tệp, dung lượng và SHA-256 của luồng dữ liệu chính. Đây là bản sao tệp, không phải ảnh hệ thống. Không sao lưu ACL, luồng NTFS phụ, mật khẩu hay phiên đăng nhập theo cơ chế riêng. Không tự đồng bộ tệp trên đám mây. Không tự vượt tệp khóa, EFS hoặc liên kết. Một lỗi sẽ dừng ca, giữ thư mục dở dang và không tạo HB.json hoàn tất. Lần chép sau dùng thư mục mới. Kiểm tra lại nguồn chỉ áp dụng cho ca vừa chép còn thông tin nguồn trong phiên. Danh sách cũ không chứng minh nguồn hiện tại đã được sao lưu đầy đủ. Không mở bản sao từ nguồn lạ.

### Bộ cài

Chọn ISO Microsoft và so SHA-256 với mã nhà phát hành của đúng phiên bản. Chữ ký setup.exe không chứng thực toàn bộ nội dung ISO. Cần xác nhận bản sao trên ổ riêng cho hai chế độ dùng Windows hiện tại.

- Cài sạch hiện xuất một chỉ mục WIM, mã SHA-256, thông tin ổ GPT và mã ca. Chưa ghi boot hay format. Chọn thư mục tạm ngoài phân vùng Windows, tuyệt đối tránh thư mục dữ liệu của khách.
- Cài sửa chữa dùng ISO, đối chiếu hệ điều hành, edition, kiến trúc và ngôn ngữ, mở Windows Setup để quét tương thích. Chỉ cho mở /Auto Upgrade sau khi quét trả 0xC1900210 và có xác nhận riêng. Chưa kiểm thử với ISO thương mại. Dừng nếu Windows Setup không giữ cả ứng dụng và dữ liệu.
- SSD mới chỉ lập hồ sơ và xuất WIM khi ổ RAW SATA hoặc NVMe có đủ định danh. RAW có thể là ổ từng chứa dữ liệu bị mất bảng phân vùng.
- Quản lý phân vùng mở Disk Management của Windows. Mọi thay đổi trong đó nằm ngoài kiểm soát của WinKit.

Trong môi trường có Windows PowerShell 5.1, Storage và DISM, chạy tập lệnh CheckPE.ps1 từ thư mục PE tin cậy với -Folder trỏ vào thư mục HB-WIM và -Backup trỏ vào thư mục chứa HB.json. Công cụ chỉ đọc, không khởi động PE, không ghi phân vùng. Tệp hồ sơ chứa định danh ổ, cần giữ riêng. Mã băm dùng để phát hiện lỗi, chưa có chữ ký xác thực hồ sơ.

### Xác minh

Hai bản EXE hỗ trợ --verify --readonly --render. Chạy tests\StudioLayout.ps1, StudioMedia.ps1, StudioIso.ps1 và StudioVhd.ps1 bằng Windows PowerShell quản trị. Bài VHD tạo tệp ổ ảo động 1 GB mới, kiểm tra loại ổ và chỉ tạo phân vùng trong ổ ảo đó. Các thử nghiệm dùng dữ liệu giả, không chứng minh Windows có thể boot.

Chưa phát hành đến khi thử được Windows 10 và 11 trong máy ảo với UEFI, hoán đổi ổ, nguồn sai, thiếu driver lưu trữ, mất nguồn, phục hồi và kiểm tra giữ dữ liệu. Chưa có luồng boot PE một lần, cài sạch trên ổ thật, tự nạp IRST/VMD, tạo EFI trên SSD mới hay chuyển tiếp Setup sau cài mới.
