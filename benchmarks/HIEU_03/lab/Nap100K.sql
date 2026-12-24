-- HIEU-03 | Sinh riêng 100.000 buổi PT để đo trên FitLifeHub_Hieu03_Lab.
-- Không dùng trên CSDL nhóm. Chạy sau Nap22Buoi.sql. Tắt Actual Execution Plan lúc nạp.
-- Không tắt trigger, không bật IsBulkSeeding. Nếu lỗi, toàn bộ lô mới được hoàn tác.
-- Dữ liệu giả có mã H3B..., độc lập với H3_PT và 23 lịch mẫu đã lưu.
USE [FitLifeHub_Hieu03_Lab];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET QUOTED_IDENTIFIER ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
IF DB_NAME()<>N'FitLifeHub_Hieu03_Lab' OR @@TRANCOUNT<>0
    THROW 52001,N'Chọn đúng Lab và mở cửa sổ truy vấn mới.',1;
IF SYSDATETIME()<'20260704'
    THROW 52002,N'Đồng hồ máy chủ phải qua 03/07/2026 để chốt toàn bộ lịch thử.',1;
IF COALESCE(TRY_CONVERT(int,SESSION_CONTEXT(N'IsBulkSeeding')),0)<>0
    THROW 52003,N'Mở phiên SSMS mới, không ở chế độ nạp hàng loạt.',1;
IF NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV='H3_HV')
   OR (SELECT COUNT_BIG(*) FROM dbo.LICH_HEN_PT WHERE MaHLV='H3_PT' AND TrangThai=N'Đã hoàn thành')<>22
    THROW 52004,N'Chạy Nap22Buoi.sql trên Lab trước. Cần đúng 22 buổi mẫu đã hoàn thành.',1;

IF EXISTS(SELECT 1 FROM dbo.NHAN_VIEN WHERE MaNV LIKE 'H3B[_]%')
   OR EXISTS(SELECT 1 FROM dbo.HOI_VIEN WHERE MaHV LIKE 'H3B[_]%')
   OR EXISTS(SELECT 1 FROM dbo.CHI_NHANH WHERE MaCN LIKE 'H3B[_]%')
   OR EXISTS(SELECT 1 FROM dbo.LOAI_DICH_VU WHERE MaLoaiDV='H3B_DV')
BEGIN
    -- Nếu lần trước đã chạy thành công, chỉ kiểm tra lại số liệu.
    IF (SELECT COUNT_BIG(*) FROM dbo.LICH_HEN_PT
        WHERE MaHLV LIKE 'H3B[_]PT%' AND TrangThai=N'Đã hoàn thành')<>100000
        THROW 52005,N'Đã có một phần mã H3B. Kiểm tra trước khi tiếp tục.',1;
    SELECT N'Đã nạp trước đó' AS KetQua,COUNT_BIG(*) AS TongLich
    FROM dbo.LICH_HEN_PT;
    RETURN;
END;

IF EXISTS(SELECT 1 FROM sys.triggers
          WHERE parent_id IN (OBJECT_ID('dbo.LICH_HEN_PT'),OBJECT_ID('dbo.LICH_SU_CONG_TAC'),
                              OBJECT_ID('dbo.LICH_SU_LUONG'),OBJECT_ID('dbo.HOA_DON'),OBJECT_ID('dbo.CT_HOA_DON'))
            AND is_disabled=1)
    THROW 52006,N'Có trigger nghiệp vụ đang tắt. Cần bật lại trên Lab.',1;

-- Mỗi HLV có 25 hội viên, mỗi hội viên đặt 20 buổi.
-- 200 HLV x 500 buổi = 100.000, 4 khung giờ/ngày trong 125 ngày.
DECLARE @Tu datetime2(0)='20260101',@T datetime2(0)='20260616',
        @DoiGia datetime2(0)='20260620',@DauLich datetime2(0)='20260301',
        @DauNap datetime2(3)=SYSDATETIME(),@MauTruoc bigint;
SELECT @MauTruoc=COUNT_BIG(*) FROM dbo.LICH_HEN_PT;

BEGIN TRY
    BEGIN TRANSACTION;

    -- Bảng số cục bộ, không cần thư viện ngoài, không phụ thuộc số dòng trong catalog.
    CREATE TABLE #H3BNum (n int NOT NULL PRIMARY KEY);
    ;WITH D AS (
        SELECT v FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) q(v)
    )
    INSERT #H3BNum(n)
    SELECT a.v+10*b.v+100*c.v+1000*d.v FROM D a CROSS JOIN D b CROSS JOIN D c CROSS JOIN D d
    WHERE a.v+10*b.v+100*c.v+1000*d.v<5000;

    CREATE TABLE #H3BBranch (
        Id int NOT NULL PRIMARY KEY,
        MaCN varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE,
        MaLT varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE,
        MaCTL varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE
    );
    INSERT #H3BBranch
    SELECT n+1,CONCAT('H3B_CN',n+1),CONCAT('H3B_LT',n+1),CONCAT('H3B_CTLT',n+1)
    FROM #H3BNum WHERE n<4;

    INSERT dbo.CHI_NHANH (MaCN,TenCN,DiaChi,SDT,GioMoCua,GioDongCua,SucChuaToiDa)
    SELECT MaCN,CONCAT(N'Chi nhánh benchmark ',Id),N'Địa chỉ dữ liệu giả',
           CONCAT('00000005',Id),'05:00','22:00',200 FROM #H3BBranch;
    INSERT dbo.LOAI_DICH_VU (MaLoaiDV,TenLoaiDV) VALUES ('H3B_DV',N'PT benchmark HIEU-03');
    INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap,MaCN,MaLoaiDV,TuLuc)
    SELECT CONCAT('H3B_CC',Id),MaCN,'H3B_DV',@Tu FROM #H3BBranch;
    INSERT dbo.GOI_DICH_VU (MaGoi,TenGoi,MaLoaiDV,SoBuoiPT,Gia)
    VALUES ('H3B_GOI',N'Gói benchmark 25 buổi','H3B_DV',25,5000000);

    CREATE TABLE #H3BPT (
        P int NOT NULL PRIMARY KEY,
        MaHLV varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE,
        MaCNCu varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        MaCNMoi varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        CTCu varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE,
        CTMoi varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE
    );
    INSERT #H3BPT
    SELECT n+1,CONCAT('H3B_PT',RIGHT(CONCAT('000',n+1),3)),a.MaCN,b.MaCN,
           CONCAT('H3B_CT',RIGHT(CONCAT('000',n+1),3),'A'),
           CONCAT('H3B_CT',RIGHT(CONCAT('000',n+1),3),'B')
    FROM #H3BNum num
    JOIN #H3BBranch a ON a.Id=1+num.n%4
    JOIN #H3BBranch b ON b.Id=1+(num.n+1)%4
    WHERE n<200;

    INSERT dbo.NHAN_VIEN (MaNV,HoTen,SDT,ChucVu,ThoiDiemVaoLam)
    SELECT MaHLV,CONCAT(N'HLV benchmark ',P),
           CONCAT('00001',RIGHT(CONCAT('00000',P),5)),N'HLV',@Tu
    FROM #H3BPT
    UNION ALL
    SELECT MaLT,CONCAT(N'Lễ tân benchmark ',Id),
           CONCAT('000020000',Id),N'Lễ tân',@Tu FROM #H3BBranch;

    -- Công tác đổi chi nhánh ngày 16/06; mức lương đổi ngày 20/06.
    INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc,DenLuc,LyDo)
    SELECT CTCu,MaHLV,MaCNCu,N'HLV',@Tu,@T,NULL FROM #H3BPT
    UNION ALL
    SELECT CTMoi,MaHLV,MaCNMoi,N'HLV',@T,NULL,N'Điều chuyển mẫu benchmark' FROM #H3BPT
    UNION ALL
    SELECT MaCTL,MaLT,MaCN,N'Lễ tân',@Tu,NULL,NULL FROM #H3BBranch;
    INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT)
    SELECT CONCAT('H3B_L',P,'A'),MaHLV,@Tu,@DoiGia,9000000,90000 FROM #H3BPT
    UNION ALL
    SELECT CONCAT('H3B_L',P,'B'),MaHLV,@DoiGia,NULL,9000000,100000 FROM #H3BPT
    UNION ALL
    SELECT CONCAT('H3B_LLT',Id),MaLT,@Tu,NULL,8000000,0 FROM #H3BBranch;

    CREATE TABLE #H3BHV (
        H int NOT NULL PRIMARY KEY,
        P int NOT NULL,
        MaHV varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE,
        MaHD varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE,
        MaDK varchar(20) COLLATE DATABASE_DEFAULT NOT NULL UNIQUE
    );
    INSERT #H3BHV
    SELECT n+1,n/25+1,
           CONCAT('H3B_HV',RIGHT(CONCAT('00000',n+1),5)),
           CONCAT('H3B_HD',RIGHT(CONCAT('00000',n+1),5)),
           CONCAT('H3B_DK',RIGHT(CONCAT('00000',n+1),5))
    FROM #H3BNum;
    INSERT dbo.HOI_VIEN (MaHV,HoTen,SDT,CCCD,NgayDangKy)
    SELECT MaHV,CONCAT(N'Hội viên benchmark ',H),
           CONCAT('09',RIGHT(CONCAT('00000000',H),8)),CONCAT('H3B_CCCD',H),'20260115'
    FROM #H3BHV;

    -- Đặt trạng thái chờ, ghi chi tiết, rồi thanh toán theo trigger hóa đơn.
    INSERT dbo.HOA_DON (MaHD,MaHV,MaNVLap,MaCN,MaCongTacLap,NgayLap,HinhThucThanhToan)
    SELECT hv.MaHD,hv.MaHV,b.MaLT,b.MaCN,b.MaCTL,
           DATEADD(HOUR,8+hv.H%10,DATEADD(DAY,hv.H%20,CONVERT(datetime2(0),'20260201'))),N'Tiền mặt'
    FROM #H3BHV hv JOIN #H3BPT p ON p.P=hv.P
    JOIN #H3BBranch b ON b.MaCN=p.MaCNCu;
    INSERT dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,SoLuong,DonGiaBan)
    SELECT MaHD,1,'H3B_GOI',1,5000000 FROM #H3BHV;
    UPDATE hd SET TrangThai=N'Đã thanh toán'
    FROM dbo.HOA_DON hd JOIN #H3BHV hv ON hv.MaHD=hd.MaHD;
    INSERT dbo.DANG_KY_GOI (MaDK,MaHV,MaGoi,MaLoaiDV,MaHD,MaCTHD,NgayBatDau,NgayKetThuc,SoBuoiPTConLai)
    SELECT MaDK,MaHV,'H3B_GOI','H3B_DV',MaHD,1,'20260301','20260703',25
    FROM #H3BHV;

    -- Lịch chuẩn được tính độc lập theo số thứ tự và hai mốc cố định.
    CREATE TABLE #H3BLich (
        P int NOT NULL,
        Slot int NOT NULL,
        MaHLV varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        MaHV varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        MaDK varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        MaCN varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        MaCT varchar(20) COLLATE DATABASE_DEFAULT NOT NULL,
        BatDau datetime2(0) NOT NULL,
        KetThuc datetime2(0) NOT NULL,
        Gia decimal(18,2) NOT NULL,
        Diem tinyint NOT NULL,
        PRIMARY KEY(P,Slot),
        UNIQUE(MaHLV,BatDau)
    );
    INSERT #H3BLich (P,Slot,MaHLV,MaHV,MaDK,MaCN,MaCT,BatDau,KetThuc,Gia,Diem)
    SELECT p.P,n.n,p.MaHLV,hv.MaHV,hv.MaDK,
           CASE WHEN x.BatDau<@T THEN p.MaCNCu ELSE p.MaCNMoi END,
           CASE WHEN x.BatDau<@T THEN p.CTCu ELSE p.CTMoi END,
           x.BatDau,DATEADD(HOUR,1,x.BatDau),
           CASE WHEN x.BatDau<@DoiGia THEN 90000 ELSE 100000 END,
           3+(p.P+n.n)%3
    FROM #H3BPT p CROSS JOIN #H3BNum n
    JOIN #H3BHV hv ON hv.H=(p.P-1)*25+n.n%25+1
    CROSS APPLY (VALUES (DATEADD(HOUR,
        CASE n.n%4 WHEN 0 THEN 8 WHEN 1 THEN 10 WHEN 2 THEN 14 ELSE 16 END,
        DATEADD(DAY,n.n/4,@DauLich)))) x(BatDau)
    WHERE n.n<500;

    IF (SELECT COUNT_BIG(*) FROM #H3BLich)<>100000
        THROW 52007,N'Không đủ 100.000 lịch trong tập chuẩn.',1;

    -- Nạp từng nhóm 10 HLV. Giữ tất cả trigger; dùng tiến độ Messages cho lô dài.
    DECLARE @P int=1,@Nhom int=10,@DaNap int=0,@SoThem int,@SoChot int;
    WHILE @P<=200
    BEGIN
        INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc,TrangThai,NgayTao)
        SELECT MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc,N'Đã đặt',DATEADD(DAY,-1,BatDau)
        FROM #H3BLich WHERE P>=@P AND P<@P+@Nhom;
        SET @SoThem=@@ROWCOUNT;
        UPDATE h SET TrangThai=N'Đã hoàn thành',
               MaCongTacSnapshot=s.MaCT,DonGiaHoaHongSnapshot=s.Gia,DiemDanhGia=s.Diem
        FROM dbo.LICH_HEN_PT h
        JOIN #H3BLich s ON s.MaHLV=h.MaHLV AND s.BatDau=h.BatDau
        WHERE s.P>=@P AND s.P<@P+@Nhom AND h.TrangThai=N'Đã đặt';
        SET @SoChot=@@ROWCOUNT;
        IF @SoThem<>5000 OR @SoChot<>@SoThem
            THROW 52008,N'Số lịch đặt hoặc chốt của lô không đúng.',1;
        SET @DaNap+=@SoChot;
        RAISERROR(N'Tiến độ nạp: %d / 100000 buổi.',10,1,@DaNap) WITH NOWAIT;
        SET @P+=@Nhom;
    END;

    -- Đối chiếu mỗi snapshot với tập mẫu và số buổi còn lại sau khi trigger trừ.
    IF (SELECT COUNT_BIG(*) FROM dbo.LICH_HEN_PT WHERE MaHLV LIKE 'H3B[_]PT%' AND TrangThai=N'Đã hoàn thành')<>100000
       OR EXISTS (
        SELECT 1 FROM #H3BLich s
        LEFT JOIN dbo.LICH_HEN_PT h ON h.MaHLV=s.MaHLV AND h.BatDau=s.BatDau
        WHERE h.MaLich IS NULL OR h.TrangThai<>N'Đã hoàn thành'
          OR h.MaHV<>s.MaHV OR h.MaDK<>s.MaDK OR h.MaCN<>s.MaCN OR h.KetThuc<>s.KetThuc
          OR h.MaCongTacSnapshot IS NULL OR h.MaCongTacSnapshot<>s.MaCT
          OR h.DonGiaHoaHongSnapshot IS NULL OR h.DonGiaHoaHongSnapshot<>s.Gia
          OR h.DiemDanhGia IS NULL OR h.DiemDanhGia<>s.Diem
       )
       OR EXISTS (SELECT 1 FROM #H3BHV hv LEFT JOIN dbo.DANG_KY_GOI dk ON dk.MaDK=hv.MaDK
                  WHERE dk.MaDK IS NULL OR dk.SoBuoiPTConLai IS NULL OR dk.SoBuoiPTConLai<>5)
       OR (SELECT COUNT_BIG(*) FROM dbo.LICH_HEN_PT)<>@MauTruoc+100000
        THROW 52009,N'Dữ liệu không khớp tập mẫu hoặc số buổi còn lại sai.',1;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT N'PASS' AS KetQua,DB_NAME() AS CSDL,
       @MauTruoc AS LichTruocNap,100000 AS LichThem,COUNT_BIG(*) AS TongLich,
       DATEDIFF_BIG(MILLISECOND,@DauNap,SYSDATETIME()) AS ThoiGianNap_ms
FROM dbo.LICH_HEN_PT;

SELECT COUNT_BIG(*) AS SoBuoiThang6,SUM(DonGiaHoaHongSnapshot) AS HoaHongThang6
FROM dbo.LICH_HEN_PT
WHERE TrangThai=N'Đã hoàn thành' AND BatDau>='20260601' AND BatDau<'20260701';
