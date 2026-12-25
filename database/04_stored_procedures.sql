-- ============================================================================
-- 04_stored_procedures.sql
-- Muc dich: Stored Procedures giai quyet 5 van de thuc te & 10 kich ban chinh
-- Tren DB Muc 2/3: FitLifeHub_Physical_New
--
-- Quy uoc chia 4 Lat cat (tranh xung dot Git khi 4 thanh vien cung code):
--   - [SLICE 1 - TUNG]:  Check-in QR < 50ms (VD1), Check-out, Bao cao Lap day (KB09)
--   - [SLICE 2 - TUAN]:  Dat/Huy/Hoan thanh lich PT chong Overbooking (VD2),
--                        Nhap kho, Xuat ban le & Hoan tra/Dieu chinh ton kho (DV-03, KB03-05)
--   - [SLICE 3 - HIEU]:  Dieu chuyen nhan su, Hoa hong PT (VD5), Job truot hang 12 thang (VD4)
--   - [SLICE 4 - TAI]:   Thanh toan xet hang O(1), Hoan tien (VD4), Bao cao Doanh thu (VD3)
-- ============================================================================

USE FitLifeHub_Physical_New;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- [SLICE 1 - TUNG: CHECK-IN < 50ms (VD1) & BAO CAO LAP DAY (VD3/KB09)]
-- (Placeholder cho TUNG-03)
-- ============================================================================


-- ============================================================================
-- [SLICE 2 - TUAN: DAT LICH PT CHONG OVERBOOKING (VD2) & QUAN LY KHO (KB03-05)]
-- (TUAN-03)
-- Danh sach Stored Procedures:
--   2.1. usp_DatLichPT             : Khoa muc tieu theo MaHLV (sp_getapplock + UPDLOCK)
--                                    va khoa goi DANG_KY_GOI -> chan 100% Overbooking.
--   2.2. usp_HuyLichPT             : Huy lich truoc gio BatDau (RB25) & hoan +1 buoi (RB24).
--   2.3. usp_HoanThanhBuoiTapPT    : Chot buoi tap sau KetThuc (RB26), luu DiemDanhGia
--                                    va chot Historical Snapshot (MaCongTacSnapshot,
--                                    DonGiaHoaHongSnapshot) phuc vu VD5 (Hieu).
--   2.4. usp_NhapKhoVaGhiTheKho    : Nhap kho an toan dong thoi, tu tang TON_KHO va ghi the kho.
--   2.5. usp_XuatKhoBanLe          : Sub-proc tru ton kho an toan (DV-03) cho Tai goi trong
--                                    giao dich thanh toan hoa don (ho tro nested transaction).
--   2.6. usp_HoanTraTonKho         : Sub-proc hoan kho an toan cho Tai goi khi hoan tien hoa don.
--   2.7. usp_DieuChinhTonKho       : Dieu chinh kiem ke kho (+/-) khong cho am & ghi the kho.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 2.1. dbo.usp_DatLichPT (Giai quyet Van de 2 - Chong Overbooking PT 100%)
-- Co che khoa dong thoi (Concurrency Control):
--   1) sp_getapplock @Resource = N'PT_BOOKING_' + @MaHLV, @LockMode = 'Exclusive',
--      @LockOwner = 'Transaction' -> tuan tu hoa cac giao dich dat cung 1 HLV,
--      KHONG chan cac HLV khac (giu thong luong cao tren 220+ HLV).
--   2) SELECT 1 FROM NHAN_VIEN WITH (UPDLOCK, ROWLOCK) WHERE MaNV = @MaHLV.
--   3) SELECT ... FROM DANG_KY_GOI WITH (UPDLOCK, ROWLOCK) WHERE MaDK = @MaDK
--      -> chan 2 giao dich dat 2 HLV khac nhau cung luc rut vuot SoBuoiPTConLai.
--   Thu tu khoa co dinh (MaHLV -> MaDK) tranh Deadlock tuyet doi.
-- Luu y: Trigger TRG_LICH_HEN_PT_AfterInsert tu dong tru 1 buoi SoBuoiPTConLai
--        trong cung transaction -> SP KHONG tru tay lan 2.
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_DatLichPT
    @MaHV           VARCHAR(20),
    @MaHLV          VARCHAR(20),
    @MaCN           VARCHAR(20),
    @MaDK           VARCHAR(20),
    @BatDau         DATETIME2(0),
    @KetThuc        DATETIME2(0),
    @DelaySeconds   INT = 0,                -- Chi dung khi demo test dong thoi (0..30s)
    @MaLichMoi      BIGINT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    -- 0. Kiem tra dau vao co ban truoc khi mo giao dich
    IF @MaHV IS NULL OR @MaHLV IS NULL OR @MaCN IS NULL OR @MaDK IS NULL
        THROW 51200, N'[VD2] Thieu tham so bat buoc (MaHV, MaHLV, MaCN, MaDK).', 1;

    IF @BatDau IS NULL OR @KetThuc IS NULL OR @BatDau >= @KetThuc
        THROW 51201, N'[RB17] Thoi gian bat dau phai nho hon thoi gian ket thuc.', 1;

    IF CAST(@BatDau AS DATE) <> CAST(@KetThuc AS DATE)
        THROW 51202, N'[NSBR08] Lich hen PT phai bat dau va ket thuc trong cung mot ngay.', 1;

    IF @DelaySeconds < 0 OR @DelaySeconds > 30
        THROW 51203, N'[VD2] Tham so @DelaySeconds chi chap nhan trong khoang 0 den 30 giay.', 1;

    DECLARE @TranCount INT = @@TRANCOUNT;
    DECLARE @LockResource NVARCHAR(100) = N'PT_BOOKING_' + @MaHLV;
    DECLARE @LockResult INT;
    DECLARE @DelayStr CHAR(8);

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_DatLichPT;

        -- ====================================================================
        -- BUOC 1: KHOA MUC TIEU THEO DUNG HLV (TUAN TU HOA CUNG HLV, KHONG CHAN HLV KHAC)
        -- ====================================================================
        EXEC @LockResult = sys.sp_getapplock
            @Resource    = @LockResource,
            @LockMode    = 'Exclusive',
            @LockOwner   = 'Transaction',
            @LockTimeout = 15000;   -- Cho toi da 15 giay

        IF @LockResult < 0
            THROW 51204, N'[VD2] Khong the chiem khoa dat lich cho HLV (qua thoi gian cho khoa). Vui long thu lai.', 1;

        -- Khoa dong HLV tren NHAN_VIEN (UPDLOCK, ROWLOCK)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.NHAN_VIEN WITH (UPDLOCK, ROWLOCK)
            WHERE MaNV = @MaHLV
        )
            THROW 51205, N'[RB10] Huan luyen vien khong ton tai trong he thong.', 1;

        -- Khoa dong goi dang ky (UPDLOCK, ROWLOCK) de bao ve SoBuoiPTConLai (RB14/RB24)
        DECLARE @DK_MaHV            VARCHAR(20);
        DECLARE @DK_MaGoi           VARCHAR(20);
        DECLARE @DK_TrangThai       NVARCHAR(20);
        DECLARE @DK_NgayBatDau      DATE;
        DECLARE @DK_NgayKetThuc     DATE;
        DECLARE @DK_SoBuoiPTConLai  INT;
        DECLARE @Goi_SoBuoiPT       INT;

        SELECT
            @DK_MaHV           = dk.MaHV,
            @DK_MaGoi          = dk.MaGoi,
            @DK_TrangThai      = dk.TrangThai,
            @DK_NgayBatDau     = dk.NgayBatDau,
            @DK_NgayKetThuc    = dk.NgayKetThuc,
            @DK_SoBuoiPTConLai = dk.SoBuoiPTConLai,
            @Goi_SoBuoiPT      = g.SoBuoiPT
        FROM dbo.DANG_KY_GOI dk WITH (UPDLOCK, ROWLOCK)
        JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
        WHERE dk.MaDK = @MaDK;

        -- ====================================================================
        -- BUOC 2: KIEM TRA TOAN BO RANG BUOC NGHIEP VU TRONG VUNG KHOA
        -- ====================================================================
        IF @DK_MaHV IS NULL
            THROW 51206, N'[RB23] Khong tim thay ma dang ky goi PT (@MaDK).', 1;

        IF @DK_MaHV <> @MaHV
            THROW 51207, N'[RB09] Goi dang ky PT nay khong thuoc ve hoi vien dang dat lich.', 1;

        IF @DK_TrangThai <> N'Hoạt động' OR ISNULL(@Goi_SoBuoiPT, 0) <= 0
            THROW 51208, N'[RB23] Dang ky goi khong o trang thai Hoạt động hoac khong phai goi PT 1-1.', 1;

        IF CAST(@BatDau AS DATE) < @DK_NgayBatDau OR CAST(@KetThuc AS DATE) > @DK_NgayKetThuc
            THROW 51209, N'[RB23] Thoi gian tap nam ngoai thoi han hieu luc cua goi PT.', 1;

        IF ISNULL(@DK_SoBuoiPTConLai, 0) < 1
            THROW 51210, N'[RB14/RB24] Goi PT da het so buoi con lai (SoBuoiPTConLai = 0).', 1;

        -- Kiem tra trang thai hoi vien
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.HOI_VIEN
            WHERE MaHV = @MaHV AND TrangThai = N'Hoạt động'
        )
            THROW 51211, N'[RB09] Hoi vien khong ton tai hoac khong o trang thai Hoạt động.', 1;

        -- Kiem tra chi nhanh dang hoat dong & gio mo cua (NSBR08)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.CHI_NHANH
            WHERE MaCN = @MaCN
              AND TrangThai = N'Hoạt động'
              AND CAST(@BatDau AS TIME(0))  >= GioMoCua
              AND CAST(@KetThuc AS TIME(0)) <= GioDongCua
        )
            THROW 51212, N'[NSBR08] Chi nhanh khong hoat dong hoac khung gio tap nam ngoai gio mo cua.', 1;

        -- Kiem tra HLV co khoang cong tac chuc vu 'HLV' tai dung MaCN trong suot buoi tap (RB10/NSBR07)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.LICH_SU_CONG_TAC
            WHERE MaNV = @MaHLV
              AND MaCN = @MaCN
              AND ChucVu = N'HLV'
              AND TuLuc <= @BatDau
              AND (DenLuc IS NULL OR @KetThuc <= DenLuc)
        )
            THROW 51213, N'[RB10/NSBR07] HLV khong cong tac voi chuc vu HLV tai chi nhanh nay trong khung gio dat.', 1;

        -- Kiem tra chi nhanh co cung cap dich vu PT trong khung gio tap (NSBR07)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.DICH_VU_CHI_NHANH dvcn
            JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
            WHERE dvcn.MaCN = @MaCN
              AND ldv.TenLoaiDV LIKE N'%PT%'
              AND dvcn.TuLuc <= @BatDau
              AND (dvcn.DenLuc IS NULL OR @KetThuc <= dvcn.DenLuc)
        )
            THROW 51214, N'[NSBR07] Chi nhanh khong cung cap dich vu PT 1-1 trong khung gio nay.', 1;

        -- ====================================================================
        -- BUOC 3: KIEM TRA TRUNG LICH HLV (SU DUNG FILTERED INDEX IX_LichHenPT_HLV_Active)
        -- Luu y ky thuat: KHONG dung HOLDLOCK tren LICH_HEN_PT vi Serializable Key-Range
        -- Lock co the khoa tran sang HLV khac khi HLV nay chua co lich tuong lai!
        -- Viec tuan tu hoa cung HLV da duoc bao dam 100% boi sp_getapplock + NHAN_VIEN UPDLOCK.
        -- ====================================================================
        IF EXISTS (
            SELECT 1
            FROM dbo.LICH_HEN_PT
            WHERE MaHLV = @MaHLV
              AND TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
              AND BatDau < @KetThuc
              AND KetThuc > @BatDau
        )
            THROW 51215, N'[RB20/VD2] HLV da co lich hen trung khung gio nay (da chan Overbooking).', 1;

        -- Kiem tra them: cung 1 hoi vien khong the tap 2 buoi PT chong gio nhau
        IF EXISTS (
            SELECT 1
            FROM dbo.LICH_HEN_PT
            WHERE MaHV = @MaHV
              AND TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
              AND BatDau < @KetThuc
              AND KetThuc > @BatDau
        )
            THROW 51216, N'[VD2] Hoi vien da co mot lich hen PT khac bi trung khung gio nay.', 1;

        -- Dung cho kich ban demo 2 cua so SSMS (giu khoa trong luc cho -> cua so 2 phai doi va bi chan)
        IF @DelaySeconds > 0
        BEGIN
            SET @DelayStr = CONVERT(CHAR(8), DATEADD(SECOND, @DelaySeconds, CAST('00:00:00' AS TIME(0))), 108);
            WAITFOR DELAY @DelayStr;
        END;

        -- ====================================================================
        -- BUOC 4: CHEN LICH HEN PT
        -- Trigger TRG_LICH_HEN_PT_AfterInsert tu dong tru SoBuoiPTConLai = SoBuoiPTConLai - 1
        -- ====================================================================
        INSERT INTO dbo.LICH_HEN_PT (MaHV, MaHLV, MaCN, MaDK, BatDau, KetThuc, TrangThai)
        VALUES (@MaHV, @MaHLV, @MaCN, @MaDK, @BatDau, @KetThuc, N'Đã đặt');

        SET @MaLichMoi = SCOPE_IDENTITY();

        IF @TranCount = 0
            COMMIT TRAN;

        -- Tra ve thong tin lich vua tao + so buoi con lai moi nhat
        SELECT
            lh.MaLich,
            lh.MaHV,
            lh.MaHLV,
            lh.MaCN,
            lh.MaDK,
            lh.BatDau,
            lh.KetThuc,
            lh.TrangThai,
            dk.SoBuoiPTConLai
        FROM dbo.LICH_HEN_PT lh
        JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = lh.MaDK
        WHERE lh.MaLich = @MaLichMoi;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_DatLichPT;
        END;
        THROW;
    END CATCH;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.2. dbo.usp_HuyLichPT (RB24, RB25)
--  - Chi cho huy lich dang 'Đã đặt' va truoc gio BatDau.
--  - Chan huy lich 'Đã hoàn thành' hoac da 'Hủy'.
--  - Trigger TRG_LICH_HEN_PT_AfterUpdate tu dong hoan +1 buoi vao DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_HuyLichPT
    @MaLich BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @MaLich IS NULL
        THROW 51220, N'[RB25] Thieu ma lich hen (@MaLich).', 1;

    DECLARE @TranCount INT = @@TRANCOUNT;
    DECLARE @MaDK      VARCHAR(20);
    DECLARE @TrangThai NVARCHAR(20);
    DECLARE @BatDau    DATETIME2(0);
    DECLARE @LockDummy INT;

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_HuyLichPT;

        SELECT
            @MaDK      = MaDK,
            @TrangThai = TrangThai,
            @BatDau    = BatDau
        FROM dbo.LICH_HEN_PT WITH (UPDLOCK, ROWLOCK)
        WHERE MaLich = @MaLich;

        IF @MaDK IS NULL
            THROW 51221, N'[RB25] Khong tim thay lich hen PT can huy.', 1;

        IF @TrangThai = N'Đã hoàn thành'
            THROW 51222, N'[RB25] Khong duoc huy lich hen PT da o trang thai "Đã hoàn thành".', 1;

        IF @TrangThai = N'Hủy'
            THROW 51223, N'[RB25] Lich hen PT nay da duoc huy truoc do.', 1;

        IF SYSDATETIME() >= @BatDau
            THROW 51224, N'[RB25] Chi duoc huy lich hen PT truoc gio bat dau buoi tap.', 1;

        -- Khoa dong DANG_KY_GOI truoc khi Trigger hoan +1 buoi (khong tra result set phu)
        SELECT @LockDummy = 1
        FROM dbo.DANG_KY_GOI WITH (UPDLOCK, ROWLOCK)
        WHERE MaDK = @MaDK;

        -- Trigger TRG_LICH_HEN_PT_AfterUpdate se tu dong cong +1 vao SoBuoiPTConLai
        UPDATE dbo.LICH_HEN_PT
        SET TrangThai = N'Hủy'
        WHERE MaLich = @MaLich;

        IF @TranCount = 0
            COMMIT TRAN;

        SELECT
            lh.MaLich,
            lh.MaHV,
            lh.MaHLV,
            lh.MaCN,
            lh.MaDK,
            lh.BatDau,
            lh.KetThuc,
            lh.TrangThai,
            dk.SoBuoiPTConLai
        FROM dbo.LICH_HEN_PT lh
        JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = lh.MaDK
        WHERE lh.MaLich = @MaLich;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_HuyLichPT;
        END;
        THROW;
    END CATCH;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.3. dbo.usp_HoanThanhBuoiTapPT (RB26, Gop 1-1 Danh gia & Snapshot VD5)
--  - Chuyen 'Đã đặt' -> 'Đã hoàn thành' sau gio KetThuc (RB26).
--  - Tu dong chot Historical Snapshot theo thiet ke cua Hieu (VD5):
--      + MaCongTacSnapshot: tu LICH_SU_CONG_TAC bao phu [BatDau, KetThuc] tai dung MaCN
--      + DonGiaHoaHongSnapshot: tu LICH_SU_LUONG hieu luc tai BatDau [TuLuc, DenLuc)
--  - Nhan DiemDanhGia (1..5) va NhanXetHV (ho tro cap nhat bo sung danh gia
--    neu buoi tap da o trang thai 'Đã hoàn thành' ma khong lam doi Snapshot).
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_HoanThanhBuoiTapPT
    @MaLich      BIGINT,
    @DiemDanhGia TINYINT = NULL,
    @NhanXetHV   NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @MaLich IS NULL
        THROW 51230, N'[RB26] Thieu ma lich hen (@MaLich).', 1;

    IF @DiemDanhGia IS NOT NULL AND (@DiemDanhGia < 1 OR @DiemDanhGia > 5)
        THROW 51231, N'[DanhGia] Diem danh gia HLV phai nam trong khoang tu 1 den 5 sao.', 1;

    DECLARE @TranCount              INT = @@TRANCOUNT;
    DECLARE @MaHLV                  VARCHAR(20);
    DECLARE @MaCN                   VARCHAR(20);
    DECLARE @BatDau                 DATETIME2(0);
    DECLARE @KetThuc                DATETIME2(0);
    DECLARE @TrangThai              NVARCHAR(20);
    DECLARE @MaCongTacSnapshot      VARCHAR(20);
    DECLARE @DonGiaHoaHongSnapshot  DECIMAL(18, 2);

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_HoanThanhPT;

        SELECT
            @MaHLV     = MaHLV,
            @MaCN      = MaCN,
            @BatDau    = BatDau,
            @KetThuc   = KetThuc,
            @TrangThai = TrangThai
        FROM dbo.LICH_HEN_PT WITH (UPDLOCK, ROWLOCK)
        WHERE MaLich = @MaLich;

        IF @MaHLV IS NULL
            THROW 51232, N'[RB26] Khong tim thay lich hen PT.', 1;

        IF @TrangThai = N'Hủy'
            THROW 51233, N'[RB26] Khong the xac nhan hoan thanh cho lich hen da bi huy.', 1;

        IF @TrangThai = N'Đã hoàn thành'
        BEGIN
            -- Cho phep hoi vien bo sung / cap nhat danh gia sau khi da hoan thanh (giu bat bien Snapshot)
            IF @DiemDanhGia IS NULL AND @NhanXetHV IS NULL
                THROW 51234, N'[RB26] Lich hen PT nay da o trang thai "Đã hoàn thành".', 1;

            UPDATE dbo.LICH_HEN_PT
            SET DiemDanhGia = COALESCE(@DiemDanhGia, DiemDanhGia),
                NhanXetHV   = COALESCE(@NhanXetHV, NhanXetHV)
            WHERE MaLich = @MaLich;
        END
        ELSE
        BEGIN
            -- TrangThai = N'Đã đặt' -> kiem tra da qua gio KetThuc (RB26)
            IF SYSDATETIME() < @KetThuc
                THROW 51235, N'[RB26] Chi duoc xac nhan "Đã hoàn thành" sau khi buoi tap da ket thuc.', 1;

            -- Chot Snapshot khoang cong tac HLV tai dung chi nhanh trong suot buoi tap (VD5)
            SELECT TOP (1) @MaCongTacSnapshot = ct.MaCongTac
            FROM dbo.LICH_SU_CONG_TAC ct
            WHERE ct.MaNV = @MaHLV
              AND ct.MaCN = @MaCN
              AND ct.ChucVu = N'HLV'
              AND ct.TuLuc <= @BatDau
              AND (ct.DenLuc IS NULL OR @KetThuc <= ct.DenLuc)
            ORDER BY ct.TuLuc DESC;

            IF @MaCongTacSnapshot IS NULL
                THROW 51236, N'[VD5/NSBR07] Khong tim thay khoang cong tac HLV hop le tai chi nhanh de chot Snapshot.', 1;

            -- Chot Snapshot don gia hoa hong PT hieu luc tai thoi diem BatDau (NSBR11)
            SELECT TOP (1) @DonGiaHoaHongSnapshot = l.DonGiaHoaHongPT
            FROM dbo.LICH_SU_LUONG l
            WHERE l.MaNV = @MaHLV
              AND l.TuLuc <= @BatDau
              AND (l.DenLuc IS NULL OR @BatDau < l.DenLuc)
            ORDER BY l.TuLuc DESC;

            IF @DonGiaHoaHongSnapshot IS NULL
                THROW 51237, N'[VD5/NSBR11] Khong tim thay don gia hoa hong PT hieu luc tai thoi diem buoi tap.', 1;

            UPDATE dbo.LICH_HEN_PT
            SET TrangThai             = N'Đã hoàn thành',
                MaCongTacSnapshot     = @MaCongTacSnapshot,
                DonGiaHoaHongSnapshot = @DonGiaHoaHongSnapshot,
                DiemDanhGia           = @DiemDanhGia,
                NhanXetHV             = @NhanXetHV
            WHERE MaLich = @MaLich;
        END;

        IF @TranCount = 0
            COMMIT TRAN;

        SELECT
            MaLich,
            MaHV,
            MaHLV,
            MaCN,
            MaDK,
            BatDau,
            KetThuc,
            TrangThai,
            DiemDanhGia,
            NhanXetHV,
            MaCongTacSnapshot,
            DonGiaHoaHongSnapshot
        FROM dbo.LICH_HEN_PT
        WHERE MaLich = @MaLich;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_HoanThanhPT;
        END;
        THROW;
    END CATCH;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.4. dbo.usp_NhapKhoVaGhiTheKho (KB05 - DV-03, DV-06, DV-07)
--  - Khoa dong TON_KHO (UPDLOCK, HOLDLOCK) theo (MaCN, MaSP) de tranh race condition
--    khi nhap kho dong thoi voi xuat ban le.
--  - Tu khoi tao dong TON_KHO = 0 neu san pham lan dau duoc nhap ve chi nhanh.
--  - Chen DON_NHAP_HANG -> Trigger TRG_DON_NHAP_HANG_CongKhoVaTheKho se tu dong
--    cong TON_KHO.SoLuong va sinh dong the kho 'Nhập kho' vao LICH_SU_TON_KHO.
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_NhapKhoVaGhiTheKho
    @MaDonNhap  VARCHAR(20),
    @MaCN       VARCHAR(20),
    @MaSP       VARCHAR(20),
    @SoLuong    INT,
    @DonGia     DECIMAL(18, 2),
    @MaNVNhap   VARCHAR(20),
    @NgayNhap   DATETIME2(0) = NULL,
    @GhiChu     NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @MaDonNhap IS NULL OR LEN(LTRIM(RTRIM(@MaDonNhap))) = 0
        THROW 51240, N'[KHO] Ma don nhap hang khong duoc de trong.', 1;

    IF @SoLuong IS NULL OR @SoLuong <= 0
        THROW 51241, N'[DV-06] So luong nhap hang phai lon hon 0.', 1;

    IF @DonGia IS NULL OR @DonGia < 0
        THROW 51242, N'[DV-06] Don gia nhap hang khong duoc am.', 1;

    DECLARE @TranCount INT = @@TRANCOUNT;
    DECLARE @ThoiDiemNhap DATETIME2(0) = ISNULL(@NgayNhap, SYSDATETIME());

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_NhapKho;

        IF NOT EXISTS (SELECT 1 FROM dbo.CHI_NHANH WHERE MaCN = @MaCN AND TrangThai = N'Hoạt động')
            THROW 51243, N'[KHO] Chi nhanh khong ton tai hoac khong con hoat dong.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.SAN_PHAM_BAN_LE WHERE MaSP = @MaSP)
            THROW 51244, N'[KHO] San pham ban le khong ton tai.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.NHAN_VIEN WHERE MaNV = @MaNVNhap)
            THROW 51245, N'[KHO] Nhan vien nhap kho khong ton tai.', 1;

        IF EXISTS (SELECT 1 FROM dbo.DON_NHAP_HANG WHERE MaDonNhap = @MaDonNhap)
            THROW 51246, N'[KHO] Ma don nhap hang da ton tai.', 1;

        -- Khoa dong TON_KHO (hoac khoi tao = 0 neu chi nhanh lan dau nhap san pham nay)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.TON_KHO WITH (UPDLOCK, HOLDLOCK)
            WHERE MaCN = @MaCN AND MaSP = @MaSP
        )
        BEGIN
            INSERT INTO dbo.TON_KHO (MaCN, MaSP, SoLuong, TrangThai, NgayCapNhat)
            VALUES (@MaCN, @MaSP, 0, N'Đang bán', @ThoiDiemNhap);
        END;

        -- Chen chung tu nhap hang:
        -- Trigger TRG_DON_NHAP_HANG_CongKhoVaTheKho tu dong cong TON_KHO va ghi LICH_SU_TON_KHO
        INSERT INTO dbo.DON_NHAP_HANG (MaDonNhap, MaCN, MaSP, SoLuong, DonGia, NgayNhap, MaNVNhap, GhiChu)
        VALUES (@MaDonNhap, @MaCN, @MaSP, @SoLuong, @DonGia, @ThoiDiemNhap, @MaNVNhap, @GhiChu);

        IF @TranCount = 0
            COMMIT TRAN;

        -- Tra ve chung tu vua lap kem ton kho moi nhat
        SELECT
            d.MaDonNhap,
            d.MaCN,
            d.MaSP,
            d.SoLuong,
            d.DonGia,
            d.ThanhTien,
            d.NgayNhap,
            d.MaNVNhap,
            d.GhiChu,
            tk.SoLuong    AS TonKhoMoi,
            tk.TrangThai  AS TrangThaiTonKho
        FROM dbo.DON_NHAP_HANG d
        JOIN dbo.TON_KHO tk ON tk.MaCN = d.MaCN AND tk.MaSP = d.MaSP
        WHERE d.MaDonNhap = @MaDonNhap;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_NhapKho;
        END;
        THROW;
    END CATCH;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.5. dbo.usp_XuatKhoBanLe (Sub-proc tru ton kho an toan DV-03 cho TAI-03)
--  - Duoc Tai goi truc tiep ben trong usp_LapVaThanhToanHoaDon cho moi dong CT_HOA_DON
--    ban san pham le (MaSP IS NOT NULL).
--  - Ho tro Nested Transaction (SAVE TRAN) + khoa dong TON_KHO (UPDLOCK, HOLDLOCK).
--  - Chan tuyet doi ton kho am (DV-03), tu chuyen TrangThai = 'Hết hàng' khi ve 0,
--    va ghi 1 dong the kho 'Xuất bán' voi MaChungTu = @MaHD vao LICH_SU_TON_KHO.
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_XuatKhoBanLe
    @MaCN           VARCHAR(20),
    @MaSP           VARCHAR(20),
    @SoLuongXuat    INT,
    @MaHD           VARCHAR(30),
    @MaNVThucHien   VARCHAR(20) = NULL,
    @ThoiDiem       DATETIME2(0) = NULL,
    @LyDo           NVARCHAR(255) = NULL,
    @SoLuongSau     INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @MaCN IS NULL OR @MaSP IS NULL OR @MaHD IS NULL
        THROW 51250, N'[DV-03] Thieu tham so bat buoc (MaCN, MaSP, MaHD) khi xuat kho ban le.', 1;

    IF @SoLuongXuat IS NULL OR @SoLuongXuat <= 0
        THROW 51251, N'[DV-03] So luong xuat ban phai lon hon 0.', 1;

    DECLARE @TranCount      INT = @@TRANCOUNT;
    DECLARE @ThoiDiemGD     DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @TonHienTai     INT;
    DECLARE @TrangThaiKho   NVARCHAR(30);

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_XuatKhoBanLe;

        -- Khoa dong TON_KHO (UPDLOCK, HOLDLOCK) tranh race condition 2 quay POS ban cung 1 mon cuoi
        SELECT
            @TonHienTai   = SoLuong,
            @TrangThaiKho = TrangThai
        FROM dbo.TON_KHO WITH (UPDLOCK, HOLDLOCK)
        WHERE MaCN = @MaCN AND MaSP = @MaSP;

        IF @TonHienTai IS NULL
            THROW 51252, N'[DV-03/DV-07] San pham chua duoc khai bao ton kho tai chi nhanh nay.', 1;

        IF @TrangThaiKho = N'Ngừng bán'
            THROW 51253, N'[DV-04] San pham nay dang o trang thai Ngừng bán tai chi nhanh.', 1;

        IF @TonHienTai < @SoLuongXuat
            THROW 51254, N'[DV-03] Ton kho tai chi nhanh khong du so luong de xuat ban.', 1;

        SET @SoLuongSau = @TonHienTai - @SoLuongXuat;

        UPDATE dbo.TON_KHO
        SET SoLuong     = @SoLuongSau,
            TrangThai   = CASE WHEN @SoLuongSau = 0 THEN N'Hết hàng' ELSE TrangThai END,
            NgayCapNhat = @ThoiDiemGD
        WHERE MaCN = @MaCN AND MaSP = @MaSP;

        INSERT INTO dbo.LICH_SU_TON_KHO (
            MaCN, MaSP, ThoiDiem, LoaiBienDong,
            SoLuongThayDoi, SoLuongSauBienDong,
            MaChungTu, MaNVThucHien, LyDo
        )
        VALUES (
            @MaCN, @MaSP, @ThoiDiemGD, N'Xuất bán',
            -@SoLuongXuat, @SoLuongSau,
            @MaHD, @MaNVThucHien,
            ISNULL(@LyDo, N'Xuất bán theo hóa đơn ' + @MaHD)
        );

        IF @TranCount = 0
            COMMIT TRAN;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_XuatKhoBanLe;
        END;
        THROW;
    END CATCH;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.6. dbo.usp_HoanTraTonKho (Sub-proc hoan ton kho cho TAI-03 khi hoan tien HD)
--  - Duoc Tai goi trong usp_HoanTienHoaDon khi hoa don co dong ban san pham le.
--  - Ho tro Nested Transaction (SAVE TRAN) + khoa dong TON_KHO (UPDLOCK, HOLDLOCK).
--  - Cong lai TON_KHO va ghi 1 dong the kho 'Hoàn trả' voi MaChungTu = @MaHD.
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_HoanTraTonKho
    @MaCN           VARCHAR(20),
    @MaSP           VARCHAR(20),
    @SoLuongHoan    INT,
    @MaHD           VARCHAR(30),
    @MaNVThucHien   VARCHAR(20) = NULL,
    @ThoiDiem       DATETIME2(0) = NULL,
    @LyDo           NVARCHAR(255) = NULL,
    @SoLuongSau     INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @MaCN IS NULL OR @MaSP IS NULL OR @MaHD IS NULL
        THROW 51260, N'[KHO] Thieu tham so bat buoc (MaCN, MaSP, MaHD) khi hoan tra ton kho.', 1;

    IF @SoLuongHoan IS NULL OR @SoLuongHoan <= 0
        THROW 51261, N'[KHO] So luong hoan tra phai lon hon 0.', 1;

    DECLARE @TranCount  INT = @@TRANCOUNT;
    DECLARE @ThoiDiemGD DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @TonHienTai INT;

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_HoanTraTonKho;

        SELECT @TonHienTai = SoLuong
        FROM dbo.TON_KHO WITH (UPDLOCK, HOLDLOCK)
        WHERE MaCN = @MaCN AND MaSP = @MaSP;

        IF @TonHienTai IS NULL
            THROW 51262, N'[DV-07] Khong tim thay ban ghi ton kho cua san pham tai chi nhanh.', 1;

        SET @SoLuongSau = @TonHienTai + @SoLuongHoan;

        UPDATE dbo.TON_KHO
        SET SoLuong     = @SoLuongSau,
            TrangThai   = CASE WHEN TrangThai = N'Hết hàng' THEN N'Đang bán' ELSE TrangThai END,
            NgayCapNhat = @ThoiDiemGD
        WHERE MaCN = @MaCN AND MaSP = @MaSP;

        INSERT INTO dbo.LICH_SU_TON_KHO (
            MaCN, MaSP, ThoiDiem, LoaiBienDong,
            SoLuongThayDoi, SoLuongSauBienDong,
            MaChungTu, MaNVThucHien, LyDo
        )
        VALUES (
            @MaCN, @MaSP, @ThoiDiemGD, N'Hoàn trả',
            @SoLuongHoan, @SoLuongSau,
            @MaHD, @MaNVThucHien,
            ISNULL(@LyDo, N'Hoàn trả tồn kho do hủy/hoàn hóa đơn ' + @MaHD)
        );

        IF @TranCount = 0
            COMMIT TRAN;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_HoanTraTonKho;
        END;
        THROW;
    END CATCH;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.7. dbo.usp_DieuChinhTonKho (KB05 - Kiem ke / Dieu chinh ton kho an toan DV-03)
--  - @SoLuongThayDoi <> 0 (duong = tang kiem ke, am = giam do hu hong/that thoat).
--  - Chan ton kho am va ghi ro ly do vao LICH_SU_TON_KHO ('Điều chỉnh').
-- ----------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_DieuChinhTonKho
    @MaCN           VARCHAR(20),
    @MaSP           VARCHAR(20),
    @SoLuongThayDoi INT,
    @MaNVThucHien   VARCHAR(20),
    @LyDo           NVARCHAR(255),
    @MaChungTu      VARCHAR(30) = NULL,
    @ThoiDiem       DATETIME2(0) = NULL,
    @SoLuongSau     INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @SoLuongThayDoi IS NULL OR @SoLuongThayDoi = 0
        THROW 51270, N'[KHO] So luong dieu chinh ton kho phai khac 0.', 1;

    IF @LyDo IS NULL OR LEN(LTRIM(RTRIM(@LyDo))) = 0
        THROW 51271, N'[KHO] Bat buoc ghi ro ly do dieu chinh ton kho.', 1;

    DECLARE @TranCount  INT = @@TRANCOUNT;
    DECLARE @ThoiDiemGD DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @TonHienTai INT;

    BEGIN TRY
        IF @TranCount = 0
            BEGIN TRAN;
        ELSE
            SAVE TRAN Save_DieuChinhTonKho;

        IF NOT EXISTS (SELECT 1 FROM dbo.NHAN_VIEN WHERE MaNV = @MaNVThucHien)
            THROW 51272, N'[KHO] Nhan vien thuc hien dieu chinh khong ton tai.', 1;

        SELECT @TonHienTai = SoLuong
        FROM dbo.TON_KHO WITH (UPDLOCK, HOLDLOCK)
        WHERE MaCN = @MaCN AND MaSP = @MaSP;

        IF @TonHienTai IS NULL
            THROW 51273, N'[DV-07] Khong tim thay ban ghi ton kho cua san pham tai chi nhanh.', 1;

        SET @SoLuongSau = @TonHienTai + @SoLuongThayDoi;

        IF @SoLuongSau < 0
            THROW 51274, N'[DV-03] Khong the dieu chinh giam lam ton kho am.', 1;

        UPDATE dbo.TON_KHO
        SET SoLuong     = @SoLuongSau,
            TrangThai   = CASE
                              WHEN @SoLuongSau = 0 THEN N'Hết hàng'
                              WHEN TrangThai = N'Hết hàng' AND @SoLuongSau > 0 THEN N'Đang bán'
                              ELSE TrangThai
                          END,
            NgayCapNhat = @ThoiDiemGD
        WHERE MaCN = @MaCN AND MaSP = @MaSP;

        INSERT INTO dbo.LICH_SU_TON_KHO (
            MaCN, MaSP, ThoiDiem, LoaiBienDong,
            SoLuongThayDoi, SoLuongSauBienDong,
            MaChungTu, MaNVThucHien, LyDo
        )
        VALUES (
            @MaCN, @MaSP, @ThoiDiemGD, N'Điều chỉnh',
            @SoLuongThayDoi, @SoLuongSau,
            @MaChungTu, @MaNVThucHien, @LyDo
        );

        IF @TranCount = 0
            COMMIT TRAN;

        SELECT
            MaCN,
            MaSP,
            SoLuong     AS TonKhoMoi,
            TrangThai,
            NgayCapNhat
        FROM dbo.TON_KHO
        WHERE MaCN = @MaCN AND MaSP = @MaSP;
    END TRY
    BEGIN CATCH
        IF @TranCount = 0
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        END
        ELSE
        BEGIN
            IF XACT_STATE() = 1 ROLLBACK TRAN Save_DieuChinhTonKho;
        END;
        THROW;
    END CATCH;
END;
GO

-- Cap quyen EXECUTE tren cac SP cua Slice 2 (neu 06_views_security.sql da tao Role)
IF DATABASE_PRINCIPAL_ID(N'Role_HoiVien') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.usp_DatLichPT TO Role_HoiVien;
    GRANT EXECUTE ON OBJECT::dbo.usp_HuyLichPT TO Role_HoiVien;
    GRANT EXECUTE ON OBJECT::dbo.usp_HoanThanhBuoiTapPT TO Role_HoiVien;
END;
IF DATABASE_PRINCIPAL_ID(N'Role_LeTan') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.usp_DatLichPT TO Role_LeTan;
    GRANT EXECUTE ON OBJECT::dbo.usp_HuyLichPT TO Role_LeTan;
    GRANT EXECUTE ON OBJECT::dbo.usp_XuatKhoBanLe TO Role_LeTan;
END;
IF DATABASE_PRINCIPAL_ID(N'Role_HLV') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.usp_HoanThanhBuoiTapPT TO Role_HLV;
END;
IF DATABASE_PRINCIPAL_ID(N'Role_QuanLyCN') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.usp_DatLichPT TO Role_QuanLyCN;
    GRANT EXECUTE ON OBJECT::dbo.usp_HuyLichPT TO Role_QuanLyCN;
    GRANT EXECUTE ON OBJECT::dbo.usp_HoanThanhBuoiTapPT TO Role_QuanLyCN;
    GRANT EXECUTE ON OBJECT::dbo.usp_NhapKhoVaGhiTheKho TO Role_QuanLyCN;
    GRANT EXECUTE ON OBJECT::dbo.usp_XuatKhoBanLe TO Role_QuanLyCN;
    GRANT EXECUTE ON OBJECT::dbo.usp_HoanTraTonKho TO Role_QuanLyCN;
    GRANT EXECUTE ON OBJECT::dbo.usp_DieuChinhTonKho TO Role_QuanLyCN;
END;
IF DATABASE_PRINCIPAL_ID(N'Role_GiamDoc') IS NOT NULL
BEGIN
    GRANT EXECUTE ON OBJECT::dbo.usp_NhapKhoVaGhiTheKho TO Role_GiamDoc;
    GRANT EXECUTE ON OBJECT::dbo.usp_DieuChinhTonKho TO Role_GiamDoc;
END;
GO


-- ============================================================================
-- [SLICE 3 - HIEU: DIEU CHUYEN NHAN SU, HOA HONG PT (VD5) & JOB 12 THANG (VD4)]
-- (Placeholder cho HIEU-03)
-- ============================================================================


-- ============================================================================
-- [SLICE 4 - TAI: THANH TOAN XET HANG O(1), HOAN TIEN (VD4) & DOANH THU (VD3)]
-- ============================================================================

-- Danh sách dòng hàng gửi vào procedure lập và thanh toán hóa đơn.
-- Mỗi dòng chọn đúng một trong MaGoi hoặc MaSP. Các kiểm tra nghiệp vụ
-- được thực hiện trong procedure trước khi ghi dữ liệu.
IF TYPE_ID(N'dbo.TVP_DongHoaDon') IS NULL
    EXEC(N'CREATE TYPE dbo.TVP_DongHoaDon AS TABLE (
        MaCTHD INT NOT NULL PRIMARY KEY,
        MaGoi VARCHAR(20) NULL,
        MaSP VARCHAR(20) NULL,
        SoLuong INT NOT NULL,
        DonGiaBan DECIMAL(18,2) NOT NULL
    )');
GO

-- Giao dịch này tạo hóa đơn, ghi chi tiết và chuyển trạng thái thanh toán.
-- Trigger trên HOA_DON chịu trách nhiệm cập nhật điểm, doanh thu và chi tiêu.
CREATE OR ALTER PROCEDURE dbo.usp_LapVaThanhToanHoaDon
    @MaHD VARCHAR(20),
    @MaHV VARCHAR(20),
    @MaNVLap VARCHAR(20),
    @MaCN VARCHAR(20),
    @MaCongTacLap VARCHAR(20),
    @HinhThucThanhToan NVARCHAR(20),
    @GiamGia DECIMAL(18,2),
    @DongHoaDon dbo.TVP_DongHoaDon READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM @DongHoaDon)
        THROW 52001, N'Hóa đơn cần có ít nhất một dòng chi tiết.', 1;

    IF EXISTS (
        SELECT 1 FROM @DongHoaDon
        WHERE (MaGoi IS NULL AND MaSP IS NULL)
           OR (MaGoi IS NOT NULL AND MaSP IS NOT NULL)
           OR SoLuong <= 0 OR DonGiaBan < 0
    )
        THROW 52002, N'Mỗi dòng phải chọn đúng một loại hàng, số lượng dương và đơn giá không âm.', 1;

    IF @GiamGia < 0
        THROW 52003, N'Giảm giá không được âm.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS (SELECT 1 FROM dbo.HOA_DON WITH (UPDLOCK, HOLDLOCK) WHERE MaHD = @MaHD)
            THROW 52004, N'Mã hóa đơn đã tồn tại.', 1;

        INSERT dbo.HOA_DON
            (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, HinhThucThanhToan, GiamGia, TrangThai)
        VALUES
            (@MaHD, @MaHV, @MaNVLap, @MaCN, @MaCongTacLap, @HinhThucThanhToan, 0, N'Chờ thanh toán');

        INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, MaSP, SoLuong, DonGiaBan)
        SELECT @MaHD, MaCTHD, MaGoi, MaSP, SoLuong, DonGiaBan
        FROM @DongHoaDon;

        -- Chỉ áp giảm giá sau khi trigger chi tiết đã đồng bộ TongTien.
        -- Nếu cập nhật ở lệnh INSERT hóa đơn, CHECK GiamGia <= TongTien sẽ
        -- từ chối mọi hóa đơn có giảm giá vì TongTien ban đầu bằng 0.
        IF @GiamGia > 0
            UPDATE dbo.HOA_DON
            SET GiamGia = @GiamGia
            WHERE MaHD = @MaHD;

        IF EXISTS (
            SELECT 1
            FROM @DongHoaDon d
            LEFT JOIN dbo.GOI_DICH_VU g WITH (HOLDLOCK) ON g.MaGoi = d.MaGoi
            WHERE d.MaGoi IS NOT NULL
              AND (g.MaGoi IS NULL OR g.TrangThai <> N'Đang bán')
        )
            THROW 52008, N'Gói dịch vụ không tồn tại hoặc đã ngừng bán.', 1;

        -- Mỗi đơn vị gói trên chi tiết hóa đơn tạo một đăng ký và giữ khóa
        -- ghép (MaHD, MaCTHD) để đối chiếu về đúng dòng đã bán.
        DECLARE @NgayBatDau DATE = CONVERT(DATE, SYSDATETIME());
        ;WITH SoThuTu AS (
            SELECT TOP (
                ISNULL((SELECT MAX(SoLuong) FROM @DongHoaDon WHERE MaGoi IS NOT NULL), 0)
            ) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS SoLuong
            FROM sys.all_objects a
            CROSS JOIN sys.all_objects b
        )
        INSERT dbo.DANG_KY_GOI
            (MaDK, MaHV, MaGoi, MaLoaiDV, MaHD, MaCTHD,
             NgayBatDau, NgayKetThuc, TrangThai, SoBuoiPTConLai)
        SELECT
            'DK' + LEFT(REPLACE(CONVERT(VARCHAR(36), NEWID()), '-', ''), 18),
            @MaHV,
            d.MaGoi,
            g.MaLoaiDV,
            @MaHD,
            d.MaCTHD,
            @NgayBatDau,
            DATEADD(DAY, COALESCE(g.ThoiHan, 0), @NgayBatDau),
            N'Hoạt động',
            g.SoBuoiPT
        FROM @DongHoaDon d
        JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
        JOIN SoThuTu n ON n.SoLuong <= d.SoLuong
        WHERE d.MaGoi IS NOT NULL;

        -- Trừ kho theo tổng số lượng từng sản phẩm để cùng sản phẩm có thể
        -- xuất hiện ở nhiều dòng chi tiết mà vẫn kiểm tra đủ hàng chính xác.
        DECLARE @SoLuongXuat TABLE (
            MaSP VARCHAR(20) NOT NULL PRIMARY KEY,
            SoLuong INT NOT NULL
        );
        INSERT @SoLuongXuat (MaSP, SoLuong)
        SELECT MaSP, SUM(SoLuong)
        FROM @DongHoaDon
        WHERE MaSP IS NOT NULL
        GROUP BY MaSP;

        IF EXISTS (
            SELECT 1
            FROM @SoLuongXuat x
            LEFT JOIN dbo.SAN_PHAM_BAN_LE sp WITH (HOLDLOCK) ON sp.MaSP = x.MaSP
            WHERE sp.MaSP IS NULL OR sp.TrangThai <> N'Đang bán'
        )
            THROW 52005, N'Sản phẩm không tồn tại hoặc đã ngừng bán.', 1;

        IF EXISTS (
            SELECT 1
            FROM @SoLuongXuat x
            LEFT JOIN dbo.TON_KHO tk WITH (UPDLOCK, HOLDLOCK)
              ON tk.MaCN = @MaCN AND tk.MaSP = x.MaSP
            WHERE tk.MaSP IS NULL OR tk.TrangThai <> N'Đang bán' OR tk.SoLuong < x.SoLuong
        )
            THROW 52006, N'Kho không có đủ sản phẩm đang bán tại chi nhánh.', 1;

        DECLARE @TonSau TABLE (
            MaSP VARCHAR(20) NOT NULL PRIMARY KEY,
            SoLuongSauBienDong INT NOT NULL
        );

        UPDATE tk WITH (UPDLOCK, HOLDLOCK)
        SET tk.SoLuong = tk.SoLuong - x.SoLuong,
            tk.TrangThai = CASE WHEN tk.SoLuong - x.SoLuong = 0 THEN N'Hết hàng' ELSE tk.TrangThai END,
            tk.NgayCapNhat = SYSDATETIME()
        OUTPUT inserted.MaSP, inserted.SoLuong INTO @TonSau (MaSP, SoLuongSauBienDong)
        FROM dbo.TON_KHO tk
        JOIN @SoLuongXuat x ON x.MaSP = tk.MaSP
        WHERE tk.MaCN = @MaCN
          AND tk.TrangThai = N'Đang bán'
          AND tk.SoLuong >= x.SoLuong;

        IF (SELECT COUNT(*) FROM @TonSau) <> (SELECT COUNT(*) FROM @SoLuongXuat)
            THROW 52007, N'Tồn kho thay đổi đồng thời; giao dịch xuất hàng bị hủy.', 1;

        INSERT dbo.LICH_SU_TON_KHO
            (MaCN, MaSP, LoaiBienDong, SoLuongThayDoi, SoLuongSauBienDong,
             MaChungTu, MaNVThucHien, LyDo)
        SELECT @MaCN, x.MaSP, N'Xuất bán', -x.SoLuong, s.SoLuongSauBienDong,
               @MaHD, @MaNVLap, N'Xuất bán theo hóa đơn ' + @MaHD
        FROM @SoLuongXuat x
        JOIN @TonSau s ON s.MaSP = x.MaSP;

        UPDATE dbo.HOA_DON
        SET TrangThai = N'Đã thanh toán'
        WHERE MaHD = @MaHD;

        COMMIT TRANSACTION;

        SELECT MaHD, TongTien, GiamGia, SoTienThucTra, TrangThai
        FROM dbo.HOA_DON
        WHERE MaHD = @MaHD;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Hoàn tiền, hoàn kho và hủy đăng ký gói trong cùng giao dịch.
-- Trigger hóa đơn đảo điểm, chi tiêu tháng và doanh thu theo hóa đơn gốc.
CREATE OR ALTER PROCEDURE dbo.usp_HoanTienHoaDon
    @MaHD VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @TrangThai NVARCHAR(20);
        DECLARE @MaCN VARCHAR(20);
        SELECT @TrangThai = TrangThai, @MaCN = MaCN
        FROM dbo.HOA_DON WITH (UPDLOCK, HOLDLOCK)
        WHERE MaHD = @MaHD;

        IF @TrangThai IS NULL
            THROW 52009, N'Không tìm thấy hóa đơn cần hoàn tiền.', 1;

        IF @TrangThai <> N'Đã thanh toán'
            THROW 52010, N'Chỉ hoàn tiền được cho hóa đơn đã thanh toán.', 1;

        -- Dùng cùng khóa đăng ký với thủ tục đặt lịch PT để kiểm tra lịch
        -- và hủy gói trong cùng giao dịch.
        DECLARE @DangKy TABLE (MaDK VARCHAR(20) NOT NULL PRIMARY KEY);
        INSERT @DangKy (MaDK)
        SELECT dk.MaDK
        FROM dbo.DANG_KY_GOI dk WITH (UPDLOCK, HOLDLOCK)
        WHERE dk.MaHD = @MaHD;

        IF EXISTS (
            SELECT 1
            FROM @DangKy dk
            JOIN dbo.LICH_HEN_PT lh WITH (READCOMMITTEDLOCK) ON lh.MaDK = dk.MaDK
            WHERE lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
        )
            THROW 52014, N'Không thể hoàn tiền khi gói còn lịch PT đã đặt hoặc đã có buổi hoàn thành.', 1;

        DECLARE @SoLuongNhapLai TABLE (
            MaSP VARCHAR(20) NOT NULL PRIMARY KEY,
            SoLuong INT NOT NULL
        );
        INSERT @SoLuongNhapLai (MaSP, SoLuong)
        SELECT MaSP, SUM(SoLuong)
        FROM dbo.CT_HOA_DON
        WHERE MaHD = @MaHD AND MaSP IS NOT NULL
        GROUP BY MaSP;

        -- Chỉ hoàn kho khi thẻ kho chứng minh đủ số lượng đã xuất và chưa hoàn.
        IF EXISTS (
            SELECT 1
            FROM @SoLuongNhapLai x
            OUTER APPLY (
                SELECT SUM(CASE WHEN k.LoaiBienDong = N'Xuất bán' THEN -k.SoLuongThayDoi ELSE 0 END) AS DaXuat,
                       SUM(CASE WHEN k.LoaiBienDong = N'Hoàn trả' THEN k.SoLuongThayDoi ELSE 0 END) AS DaHoan
                FROM dbo.LICH_SU_TON_KHO k
                WHERE k.MaChungTu = @MaHD AND k.MaCN = @MaCN AND k.MaSP = x.MaSP
                  AND k.LoaiBienDong IN (N'Xuất bán', N'Hoàn trả')
            ) k
            WHERE COALESCE(k.DaXuat, 0) <> x.SoLuong OR COALESCE(k.DaHoan, 0) <> 0
        )
            THROW 52015, N'Thẻ kho xuất bán hoặc hoàn trả không khớp hóa đơn cần hoàn tiền.', 1;

        DECLARE @MaSP VARCHAR(20), @SoLuong INT;
        DECLARE HoanKho CURSOR LOCAL FAST_FORWARD FOR
            SELECT MaSP, SoLuong FROM @SoLuongNhapLai ORDER BY MaSP;
        OPEN HoanKho;
        FETCH NEXT FROM HoanKho INTO @MaSP, @SoLuong;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.usp_HoanTraTonKho
                @MaCN = @MaCN, @MaSP = @MaSP, @SoLuongHoan = @SoLuong, @MaHD = @MaHD;
            FETCH NEXT FROM HoanKho INTO @MaSP, @SoLuong;
        END;
        CLOSE HoanKho;
        DEALLOCATE HoanKho;

        UPDATE dk
        SET TrangThai = N'Đã hủy'
        FROM dbo.DANG_KY_GOI dk
        JOIN @DangKy d ON d.MaDK = dk.MaDK
        WHERE dk.TrangThai = N'Hoạt động';

        UPDATE dbo.HOA_DON
        SET TrangThai = N'Đã hoàn tiền'
        WHERE MaHD = @MaHD
          AND TrangThai = N'Đã thanh toán';

        IF @@ROWCOUNT <> 1
            THROW 52011, N'Trạng thái hóa đơn đã đổi; không ghi nhận hoàn tiền lần nữa.', 1;

        COMMIT TRANSACTION;

        SELECT MaHD, TrangThai, TongTien, GiamGia, SoTienThucTra
        FROM dbo.HOA_DON
        WHERE MaHD = @MaHD;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Báo cáo doanh thu theo ngày và chi nhánh từ bảng tổng hợp được trigger duy trì.
CREATE OR ALTER PROCEDURE dbo.usp_BaoCaoDoanhThu
    @TuNgay DATE,
    @DenNgay DATE,
    @MaCN VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @TuNgay IS NULL OR @DenNgay IS NULL OR @TuNgay > @DenNgay
        THROW 52012, N'Khoảng ngày báo cáo không hợp lệ.', 1;

    SELECT
        Ngay,
        MaCN,
        SoHoaDonThanhToan AS SoHoaDon,
        TongTienHang,
        TongGiamGia,
        DoanhThuThucTra
    FROM dbo.THONG_KE_DOANH_THU_NGAY
    WHERE Ngay >= @TuNgay
      AND Ngay <= @DenNgay
      AND (@MaCN IS NULL OR MaCN = @MaCN)
    ORDER BY Ngay, MaCN;
END;
GO

-- Top gói theo tổng giá trị dòng bán đã thanh toán trong sáu tháng gần nhất.
CREATE OR ALTER PROCEDURE dbo.usp_TopGoiDoanhThu6Thang
    @SoLuongTop INT = 10
AS
BEGIN
    SET NOCOUNT ON;

    IF @SoLuongTop <= 0
        THROW 52013, N'Số lượng kết quả top phải lớn hơn 0.', 1;

    DECLARE @LucChot DATETIME2(0) = SYSDATETIME();
    DECLARE @TuLuc DATETIME2(0) = DATEADD(MONTH, -6, @LucChot);

    SELECT TOP (@SoLuongTop)
        g.MaGoi,
        g.TenGoi,
        COUNT_BIG(*) AS SoDongBan,
        SUM(ct.SoLuong) AS SoLuongGoiBan,
        SUM(ct.ThanhTien) AS DoanhThuTruocGiamGia
    FROM dbo.HOA_DON hd
    JOIN dbo.CT_HOA_DON ct ON ct.MaHD = hd.MaHD
    JOIN dbo.GOI_DICH_VU g ON g.MaGoi = ct.MaGoi
    WHERE ct.MaGoi IS NOT NULL
      AND hd.TrangThai = N'Đã thanh toán'
      AND hd.NgayLap >= @TuLuc
      AND hd.NgayLap <= @LucChot
    GROUP BY g.MaGoi, g.TenGoi
    ORDER BY SUM(ct.ThanhTien) DESC, g.MaGoi;
END;
GO

-- Thống kê số lượng và tỷ lệ hội viên theo hạng hiện được lưu trên hồ sơ.
CREATE OR ALTER PROCEDURE dbo.usp_PhanBoHangHoiVien
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        h.MaHang,
        h.TenHang,
        COUNT_BIG(hv.MaHV) AS SoHoiVien,
        CAST(
            100.0 * COUNT_BIG(hv.MaHV)
            / NULLIF(SUM(COUNT_BIG(hv.MaHV)) OVER (), 0)
            AS DECIMAL(6,2)
        ) AS TyLePhanTram
    FROM dbo.HANG_HOI_VIEN h
    LEFT JOIN dbo.HOI_VIEN hv ON hv.MaHang = h.MaHang
    GROUP BY h.MaHang, h.TenHang, h.NguongChiTieu
    ORDER BY h.NguongChiTieu;
END;
GO
