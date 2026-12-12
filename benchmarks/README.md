# Benchmarks & Minh chứng Hiệu năng

Thư mục lưu các file SQL đo tốc độ so sánh **3 Mức** và ảnh chụp `Actual Execution Plan`:

* Luôn bật `SET STATISTICS IO ON; SET STATISTICS TIME ON;` và `Include Actual Execution Plan` trên SSMS trước khi đo.
* Lưu ảnh chụp vào thư mục con `screenshots/` theo quy ước tên: `KB01_M1_Before.png`, `KB01_M3_After.png`, `VD2_Overbooking_Test.png`...
* Lưu kịch bản kiểm thử đồng thời (2 cửa sổ SSMS chạy song song) cho Vấn đề 2 (Chống Overbooking PT).
