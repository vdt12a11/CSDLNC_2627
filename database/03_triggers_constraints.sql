-- ============================================================================
-- 03_triggers_constraints.sql
-- Muc dich: Cai dat he thong Trigger Set-based (an toan da dong) bao toan RBTV
-- & dong bo du lieu dan xuat tren FitLifeHub_Physical_New (Tang 2 phong thu).
-- ============================================================================

USE FitLifeHub_Physical_New;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- [SLICE 1 - TUNG: TRIGGERS CHECK_IN, CUA_KIEM_SOAT, DANG_KY_GOI]
-- (Placeholder cho TUNG-01)
-- ============================================================================


-- ============================================================================
-- [SLICE 2 - TUAN: TRIGGERS GOI_DICH_VU, DON_NHAP_HANG, TON_KHO, LICH_HEN_PT]
-- Pham vi RBTV: DV-02, DV-03, DV-06, DV-07, RB09, RB10, RB11, RB17, RB19,
--               RB20, RB23, RB24, RB25, RB26, NSBR07, NSBR08, NSBR12
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 2.1. TRG_GOI_DICH_VU_Validate (DV-02 & RB24)
--  - Goi loai 'PT 1-1' bat buoc SoBuoiPT > 0.
--  - Goi khong phai PT bat buoc ThoiHan > 0 va SoBuoiPT IS NULL hoac = 0.
--  - Cam sua SoBuoiPT cua goi da phat sinh DANG_KY_GOI (RB24).
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_GOI_DICH_VU_Validate
ON dbo.GOI_DICH_VU
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- DV-02: Kiem tra cau hinh goi theo LOAI_DICH_VU
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = i.MaLoaiDV
        WHERE (
            (ldv.TenLoaiDV LIKE N'%PT%' AND (i.SoBuoiPT IS NULL OR i.SoBuoiPT <= 0))
            OR
            (ldv.TenLoaiDV NOT LIKE N'%PT%' AND (i.ThoiHan IS NULL OR i.ThoiHan <= 0 OR ISNULL(i.SoBuoiPT, 0) > 0))
        )
    )
    BEGIN
        RAISERROR (N'[DV-02] Goi PT 1-1 bat buoc co SoBuoiPT > 0; goi the thang/nam bat buoc co ThoiHan > 0 va khong co buoi PT.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB24: Cam sua SoBuoiPT hoac MaLoaiDV cua goi da ban (da co DANG_KY_GOI)
    IF UPDATE(SoBuoiPT) OR UPDATE(MaLoaiDV)
    BEGIN
        IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM inserted i
                JOIN deleted d ON d.MaGoi = i.MaGoi
                WHERE (ISNULL(i.SoBuoiPT, -1) <> ISNULL(d.SoBuoiPT, -1) OR i.MaLoaiDV <> d.MaLoaiDV)
                  AND EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI dk WHERE dk.MaGoi = i.MaGoi)
            )
            BEGIN
                RAISERROR (N'[RB24] Khong duoc sua SoBuoiPT hoac MaLoaiDV cua goi dich vu da phat sinh dang ky. Hay tao goi moi.', 16, 1);
                ROLLBACK TRANSACTION;
                RETURN;
            END;
        END;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.2. TRG_DON_NHAP_HANG_CongKhoVaTheKho (DV-03, DV-06, DV-07)
--  - Khi chen DON_NHAP_HANG moi: tu dong cong TON_KHO.SoLuong va sinh dong
--    the kho tuong ung trong LICH_SU_TON_KHO (Set-based, an toan nhieu dong).
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_DON_NHAP_HANG_CongKhoVaTheKho
ON dbo.DON_NHAP_HANG
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- Cho phep bo qua khi dang chay script bulk seed du lieu gia lap
    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- Cong don theo tung cap (MaCN, MaSP) neu chen nhieu don nhap cung luc
    ;WITH TongNhap AS (
        SELECT MaCN, MaSP, SUM(SoLuong) AS TongSLNhap
        FROM inserted
        GROUP BY MaCN, MaSP
    )
    UPDATE tk
    SET tk.SoLuong     = tk.SoLuong + tn.TongSLNhap,
        tk.TrangThai   = CASE WHEN tk.TrangThai = N'Hết hàng' THEN N'Đang bán' ELSE tk.TrangThai END,
        tk.NgayCapNhat = SYSDATETIME()
    FROM dbo.TON_KHO tk
    JOIN TongNhap tn ON tn.MaCN = tk.MaCN AND tn.MaSP = tk.MaSP;

    -- Ghi the kho vao LICH_SU_TON_KHO
    INSERT INTO dbo.LICH_SU_TON_KHO (
        MaCN, MaSP, ThoiDiem, LoaiBienDong,
        SoLuongThayDoi, SoLuongSauBienDong,
        MaChungTu, MaNVThucHien, LyDo
    )
    SELECT
        i.MaCN,
        i.MaSP,
        i.NgayNhap,
        N'Nhập kho',
        i.SoLuong,
        tk.SoLuong,
        i.MaDonNhap,
        i.MaNVNhap,
        ISNULL(i.GhiChu, N'Nhập hàng bổ sung theo đơn ' + i.MaDonNhap)
    FROM inserted i
    JOIN dbo.TON_KHO tk ON tk.MaCN = i.MaCN AND tk.MaSP = i.MaSP;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.3. TRG_DON_NHAP_HANG_BatBien (Chong sua/xoa chung tu kho da ghi so)
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_DON_NHAP_HANG_BatBien
ON dbo.DON_NHAP_HANG
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    RAISERROR (N'[KHO] Chung tu nhap hang da ghi so khong duoc phep sua hoac xoa truc tiep. Hay lap phieu dieu chinh ton kho.', 16, 1);
    ROLLBACK TRANSACTION;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.4. TRG_LICH_HEN_PT_AfterInsert (RB10, RB19, RB20, RB23, RB24, NSBR07, NSBR08)
--  - RB19: Lich moi tao phai co TrangThai = 'Đã đặt'.
--  - NSBR08: Lich tap phai nam trong cung 1 ngay va trong gio mo cua CHI_NHANH.
--  - RB23: Goi dang ky phai con hieu luc, dang 'Hoạt động', loai PT 1-1.
--  - RB10 / NSBR07: HLV phai dang cong tac chuc vu 'HLV' tai dung MaCN trong
--    suot buoi tap, va CN dang cung cap dich vu PT.
--  - RB20: Khong trung gio voi lich chua huy khac cua cung HLV.
--  - RB24: Tu dong tru 1 buoi PT (SoBuoiPTConLai) tren DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_AfterInsert
ON dbo.LICH_HEN_PT
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- RB19: Lich hen PT moi tao bat buoc o trang thai 'Đã đặt'
    IF EXISTS (SELECT 1 FROM inserted WHERE TrangThai <> N'Đã đặt')
    BEGIN
        RAISERROR (N'[RB19] Lich hen PT moi tao bat buoc phai co trang thai "Đã đặt".', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- NSBR08: BatDau va KetThuc trong cung 1 ngay va nam trong gio mo cua chi nhanh
    IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.CHI_NHANH cn ON cn.MaCN = i.MaCN
            WHERE CAST(i.BatDau AS DATE) <> CAST(i.KetThuc AS DATE)
               OR CAST(i.BatDau AS TIME) < cn.GioMoCua
               OR CAST(i.KetThuc AS TIME) > cn.GioDongCua
               OR cn.TrangThai <> N'Hoạt động'
        )
        BEGIN
            RAISERROR (N'[NSBR08] Lich hen PT phai nam trong cung ngay va trong gio hoat dong cua chi nhanh dang mo cua.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB23: DANG_KY_GOI phai dang 'Hoạt động', la goi PT 1-1, va buoi tap nam trong thoi han goi
    IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = i.MaDK
            JOIN dbo.GOI_DICH_VU g  ON g.MaGoi = dk.MaGoi
            WHERE dk.TrangThai <> N'Hoạt động'
               OR ISNULL(g.SoBuoiPT, 0) <= 0
               OR CAST(i.BatDau AS DATE) < dk.NgayBatDau
               OR CAST(i.KetThuc AS DATE) > dk.NgayKetThuc
        )
        BEGIN
            RAISERROR (N'[RB23] Dang ky goi PT khong hop le, khong phai goi PT 1-1, da huy hoac thoi gian tap nam ngoai han goi.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB10 & NSBR07: HLV phai co khoang cong tac chuc vu 'HLV' tai dung MaCN bao phu [BatDau, KetThuc]
    IF OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.LICH_SU_CONG_TAC ct
                WHERE ct.MaNV = i.MaHLV
                  AND ct.MaCN = i.MaCN
                  AND ct.ChucVu = N'HLV'
                  AND ct.TuLuc <= i.BatDau
                  AND (ct.DenLuc IS NULL OR i.KetThuc <= ct.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N'[RB10/NSBR07] Nhan vien phu trach khong co khoang cong tac chuc vu HLV tai chi nhanh nay trong suot buoi tap.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- NSBR07 (ve 2): Chi nhanh phai cung cap dich vu PT trong toan bo buoi tap
    IF OBJECT_ID(N'dbo.DICH_VU_CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DICH_VU_CHI_NHANH dvcn
                JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
                WHERE dvcn.MaCN = i.MaCN
                  AND ldv.TenLoaiDV LIKE N'%PT%'
                  AND dvcn.TuLuc <= i.BatDau
                  AND (dvcn.DenLuc IS NULL OR i.KetThuc <= dvcn.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N'[NSBR07] Chi nhanh khong cung cap dich vu PT trong khung gio nay.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB20: Khong duoc co 2 lich chua huy cua cung HLV giao nhau (a.BatDau < b.KetThuc AND b.BatDau < a.KetThuc)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LICH_HEN_PT lh
          ON lh.MaHLV = i.MaHLV
         AND lh.MaLich <> i.MaLich
         AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
         AND i.BatDau < lh.KetThuc
         AND lh.BatDau < i.KetThuc
    )
    BEGIN
        RAISERROR (N'[RB20] HLV da co lich hen trung khung gio nay (chong Overbooking).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB24: Giu 1 buoi PT (tru SoBuoiPTConLai) - CHECK (SoBuoiPTConLai >= 0) chan am
    IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
    BEGIN
        ;WITH SoBuoiDat AS (
            SELECT MaDK, COUNT(*) AS SoBuoi
            FROM inserted
            GROUP BY MaDK
        )
        UPDATE dk
        SET dk.SoBuoiPTConLai = dk.SoBuoiPTConLai - s.SoBuoi
        FROM dbo.DANG_KY_GOI dk
        JOIN SoBuoiDat s ON s.MaDK = dk.MaDK;

        IF EXISTS (
            SELECT 1
            FROM dbo.DANG_KY_GOI dk
            JOIN inserted i ON i.MaDK = dk.MaDK
            WHERE dk.SoBuoiPTConLai < 0
        )
        BEGIN
            RAISERROR (N'[RB14/RB24] Dang ky goi PT khong du so buoi con lai de dat lich.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.5. TRG_LICH_HEN_PT_AfterUpdate (RB20, RB24, RB25, RB26, Bat bien Snapshot)
--  - RB25: Chi lich 'Đã đặt' moi duoc chuyen sang 'Hủy' va phai truoc gio BatDau.
--          Lich 'Đã hoàn thành' va 'Hủy' cam chuyen nguoc trang thai.
--  - RB26: Chi lich 'Đã đặt' moi duoc chuyen sang 'Đã hoàn thành' khi >= KetThuc.
--  - Bat bien Snapshot: Lich 'Đã hoàn thành' chi duoc cap nhat DiemDanhGia/NhanXetHV.
--  - RB24: Chuyen tu 'Đã đặt' -> 'Hủy' thi tu dong hoan +1 buoi vao DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_AfterUpdate
ON dbo.LICH_HEN_PT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- RB25 & RB26: Kiem tra chuyen trang thai hop le
    IF UPDATE(TrangThai)
    BEGIN
        -- Cam chuyen trang thai tu 'Đã hoàn thành' hoac 'Hủy' sang trang thai khac
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai <> i.TrangThai
              AND d.TrangThai IN (N'Đã hoàn thành', N'Hủy')
        )
        BEGIN
            RAISERROR (N'[RB25/RB26] Lich hen da hoan thanh hoac da huy khong duoc phep chuyen sang trang thai khac.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        -- RB25: Huy lich phai truoc gio BatDau
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N'Đã đặt'
              AND i.TrangThai = N'Hủy'
              AND SYSDATETIME() >= d.BatDau
        )
        BEGIN
            RAISERROR (N'[RB25] Chi duoc huy lich hen PT truoc gio bat dau buoi tap.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        -- RB26: Hoan thanh lich chi duoc thuc hien khi buoi tap da ket thuc
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N'Đã đặt'
              AND i.TrangThai = N'Đã hoàn thành'
              AND SYSDATETIME() < i.KetThuc
        )
        BEGIN
            RAISERROR (N'[RB26] Chi duoc xac nhan "Đã hoàn thành" sau khi buoi tap da ket thuc.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- Bat bien du lieu lich su & Snapshot cho buoi tap da hoan thanh (NSBR12)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaLich = i.MaLich
        WHERE d.TrangThai = N'Đã hoàn thành'
          AND (
              i.MaHV <> d.MaHV
              OR i.MaHLV <> d.MaHLV
              OR i.MaCN <> d.MaCN
              OR i.MaDK <> d.MaDK
              OR i.BatDau <> d.BatDau
              OR i.KetThuc <> d.KetThuc
              OR ISNULL(i.MaCongTacSnapshot, '') <> ISNULL(d.MaCongTacSnapshot, '')
              OR ISNULL(i.DonGiaHoaHongSnapshot, -1) <> ISNULL(d.DonGiaHoaHongSnapshot, -1)
          )
    )
    BEGIN
        RAISERROR (N'[NSBR12] Buoi tap PT da hoan thanh duoc khoa bat bien (chi duoc cap nhat DiemDanhGia / NhanXetHV).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB20: Neu doi HLV hoac doi khung gio tren lich chua huy -> kiem tra lai trung gio
    IF UPDATE(MaHLV) OR UPDATE(BatDau) OR UPDATE(KetThuc)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.LICH_HEN_PT lh
              ON lh.MaHLV = i.MaHLV
             AND lh.MaLich <> i.MaLich
             AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
             AND i.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
             AND i.BatDau < lh.KetThuc
             AND lh.BatDau < i.KetThuc
        )
        BEGIN
            RAISERROR (N'[RB20] Cap nhat khung gio bi trung voi lich hen khac cua cung HLV.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB24: Hoan +1 buoi PT khi lich chuyen tu 'Đã đặt' -> 'Hủy'
    IF UPDATE(TrangThai) AND OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
    BEGIN
        ;WITH SoBuoiHoan AS (
            SELECT i.MaDK, COUNT(*) AS SoBuoi
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N'Đã đặt' AND i.TrangThai = N'Hủy'
            GROUP BY i.MaDK
        )
        UPDATE dk
        SET dk.SoBuoiPTConLai = dk.SoBuoiPTConLai + h.SoBuoi
        FROM dbo.DANG_KY_GOI dk
        JOIN SoBuoiHoan h ON h.MaDK = dk.MaDK;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.6. TRG_LICH_HEN_PT_BlockDelete (NSBR12 - Khong xoa cung lich PT)
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete
ON dbo.LICH_HEN_PT
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    RAISERROR (N'[NSBR12] Khong duoc xoa cung lich hen PT. Hay chuyen trang thai sang "Hủy" (neu truoc gio tap).', 16, 1);
    ROLLBACK TRANSACTION;
END;
GO


-- ============================================================================
-- [SLICE 3 - HIEU: TRIGGERS LICH_SU_CONG_TAC, LICH_SU_LUONG, DICH_VU_CHI_NHANH]
-- (Placeholder cho HIEU-01)
-- ============================================================================


-- ============================================================================
-- [SLICE 4 - TAI: TRIGGERS HOA_DON, CT_HOA_DON, LOYALTY]
-- (Placeholder cho TAI-01)
-- ============================================================================
