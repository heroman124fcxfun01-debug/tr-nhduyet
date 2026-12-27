# phosphor_flutter (bản vá cho Catweb)

Lấy từ https://github.com/phosphor-icons/flutter (phosphor_flutter 2.1.0, giấy phép MIT).

Lý do phải vá: Flutter mới đặt `IconData` là `final`, bản chính thức kế thừa `IconData`
nên không biên dịch được.

Đã đổi:
- `PhosphorDuotoneIconData` không kế thừa `IconData` nữa, mà giữ hai `IconData` (nét và nền).
- `PhosphorIcon` vẽ hai lớp đó chồng lên nhau; nền mờ 20% như bản gốc.
- `PhosphorIcon` không vẽ lớp nền của các biểu tượng mà nền là ô vuông rời (dấu X, ba chấm, ngẫu nhiên, lặp,
  cộng, tích...): trên máy trông như bóng mờ hình vuông sau biểu tượng.
- Chỉ giữ kiểu duotone (app chỉ dùng kiểu này) để APK nhẹ.

Khi bản chính thức hỗ trợ Flutter mới thì có thể bỏ thư mục này và dùng gói trên pub.dev.
