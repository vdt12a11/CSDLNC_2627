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
-- [SLICE 1 - TUNG: TRIGGERS CHECK_IN, CUA_KIEM_SOAT, DANG_KY_GOI] (TUNG-01)
-- Pham vi RBTV: RB07, RB08, RB16, RB21, RB22, NSBR10, NSBR12
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1.1. TRG_CUA_KIEM_SOAT_ImmutableBranch (NSBR10, NSBR12)
--  - Giu nguyen MaCN cua cua da co luot CHECK_IN (muon chuyen chi nhanh
--    phai cap MaCua moi tai chi nhanh moi).
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CUA_KIEM_SOAT_ImmutableBranch
ON dbo.CUA_KIEM_SOAT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(MaCN) RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaCua = i.MaCua
        WHERE i.MaCN <> d.MaCN
          AND EXISTS (SELECT 1 FROM dbo.CHECK_IN ci WHERE ci.MaCua = i.MaCua)
    )
    BEGIN
        RAISERROR (N'[NSBR10/NSBR12] Khong duoc doi MaCN cua cua kiem soat da phat sinh luot Check-in.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.2. TRG_CHECK_IN_ValidateInsertAndOpen (RB07, RB08, RB16, RB21, RB22, NSBR10)
--  - Kiem tra cua kiem soat dang 'Hoạt động' (Composite FK da khoa dung MaCN).
--  - Kiem tra chi nhanh dang 'Hoạt động' & ThoiGianVao trong gio mo cua (neu co CHI_NHANH).
--  - Kiem tra hoi vien dang 'Hoạt động' (neu co HOI_VIEN) va co it nhat 1
--    DANG_KY_GOI dang 'Hoạt động', con hieu luc tai ThoiGianVao, thuoc dich vu
--    chi nhanh dang cung cap (neu co DICH_VU_CHI_NHANH).
--  - RB21: Chan hoi vien co > 1 luot dang mo (ThoiGianRa IS NULL) va tu dong bo
--    luot mo vao LUOT_CHECK_IN_DANG_MO.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CHECK_IN_ValidateInsertAndOpen
ON dbo.CHECK_IN
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Cua kiem soat phai dang 'Hoạt động' (RB08, NSBR10)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = i.MaCua AND c.MaCN = i.MaCN
        WHERE c.TrangThai <> N'Hoạt động'
    )
    BEGIN
        RAISERROR (N'[NSBR10] Chi duoc ghi luot Check-in tai cua kiem soat dang Hoạt động.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 2. Chi nhanh phai dang 'Hoạt động' va ThoiGianVao nam trong gio mo cua (NSBR10)
    IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.CHI_NHANH cn ON cn.MaCN = i.MaCN
            WHERE cn.TrangThai <> N'Hoạt động'
               OR CAST(i.ThoiGianVao AS TIME(0)) < cn.GioMoCua
               OR CAST(i.ThoiGianVao AS TIME(0)) > cn.GioDongCua
        )
        BEGIN
            RAISERROR (N'[NSBR10] Chi nhanh khong hoat dong hoac ThoiGianVao nam ngoai gio mo cua.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- 3. Hoi vien phai dang 'Hoạt động' (RB07, RB22)
    IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.HOI_VIEN hv ON hv.MaHV = i.MaHV
            WHERE hv.TrangThai <> N'Hoạt động'
        )
        BEGIN
            RAISERROR (N'[RB22] Hoi vien khong o trang thai Hoạt động, khong the Check-in.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- 4. Hoi vien phai co it nhat 1 DANG_KY_GOI hop le tai ThoiGianVao (RB22)
    IF OBJECT_ID(N'dbo.DICH_VU_CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DANG_KY_GOI dk
                JOIN dbo.DICH_VU_CHI_NHANH dvcn
                    ON dvcn.MaCN = i.MaCN
                   AND dvcn.MaLoaiDV = dk.MaLoaiDV
                WHERE dk.MaHV = i.MaHV
                  AND dk.TrangThai = N'Hoạt động'
                  AND CAST(i.ThoiGianVao AS DATE) BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
                  AND (dk.SoBuoiPTConLai IS NULL OR dk.SoBuoiPTConLai > 0)
                  AND dvcn.TuLuc <= i.ThoiGianVao
                  AND (dvcn.DenLuc IS NULL OR i.ThoiGianVao < dvcn.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N'[RB22] Hoi vien khong co goi hop le hoac chi nhanh khong cung cap dich vu tai thoi diem vao.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END
    ELSE
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DANG_KY_GOI dk
                WHERE dk.MaHV = i.MaHV
                  AND dk.TrangThai = N'Hoạt động'
                  AND CAST(i.ThoiGianVao AS DATE) BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
                  AND (dk.SoBuoiPTConLai IS NULL OR dk.SoBuoiPTConLai > 0)
            )
        )
        BEGIN
            RAISERROR (N'[RB22] Hoi vien khong co dang ky goi con hieu luc tai thoi diem vao.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- 5. RB21: Chan insert > 1 luot mo cho cung 1 MaHV trong batch hoac da co luot mo
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.ThoiGianRa IS NULL
        GROUP BY i.MaHV
        HAVING COUNT(*) > 1
    )
    BEGIN
        RAISERROR (N'[RB21] Mot hoi vien khong duoc co nhieu hon 1 luot Check-in dang mo.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LUOT_CHECK_IN_DANG_MO lm ON lm.MaHV = i.MaHV
        WHERE i.ThoiGianRa IS NULL
    )
    BEGIN
        RAISERROR (N'[RB21] Hoi vien da co luot Check-in dang mo (chua Check-out).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 6. Dong bo cac luot dang mo vao LUOT_CHECK_IN_DANG_MO
    INSERT INTO dbo.LUOT_CHECK_IN_DANG_MO (MaHV, MaCheckIn, MaCN, MaCua, ThoiGianVao)
    SELECT i.MaHV, i.MaCheckIn, i.MaCN, i.MaCua, i.ThoiGianVao
    FROM inserted i
    WHERE i.ThoiGianRa IS NULL;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.3. TRG_CHECK_IN_UpdateAndImmutable (RB16, RB21 & Bat bien Partition Key)
--  - Chan sua ThoiGianVao (Partition Key), MaHV, MaCN, MaCua sau khi ghi nhan.
--  - Khi Check-out (ThoiGianRa: NULL -> non-NULL): xoa khoi LUOT_CHECK_IN_DANG_MO.
--  - Khi mo lai luot (ThoiGianRa: non-NULL -> NULL): kiem tra RB21 va chen lai.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CHECK_IN_UpdateAndImmutable
ON dbo.CHECK_IN
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(MaHV) OR UPDATE(MaCN) OR UPDATE(MaCua) OR UPDATE(ThoiGianVao)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaCheckIn = i.MaCheckIn
            WHERE i.MaHV <> d.MaHV
               OR i.MaCN <> d.MaCN
               OR i.MaCua <> d.MaCua
               OR i.ThoiGianVao <> d.ThoiGianVao
        )
        BEGIN
            RAISERROR (N'[Partition/Audit] Khong duoc sua MaHV, MaCN, MaCua hoac ThoiGianVao cua luot Check-in.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    IF UPDATE(ThoiGianRa)
    BEGIN
        -- Xoa cac luot da Check-out khoi bang LUOT_CHECK_IN_DANG_MO
        DELETE lm
        FROM dbo.LUOT_CHECK_IN_DANG_MO lm
        JOIN inserted i ON i.MaCheckIn = lm.MaCheckIn
        WHERE i.ThoiGianRa IS NOT NULL;

        -- Neu co dong mo lai (ThoiGianRa chuyen ve NULL), kiem tra RB21
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaCheckIn = i.MaCheckIn
            JOIN dbo.LUOT_CHECK_IN_DANG_MO lm ON lm.MaHV = i.MaHV
            WHERE d.ThoiGianRa IS NOT NULL AND i.ThoiGianRa IS NULL
        )
        BEGIN
            RAISERROR (N'[RB21] Khong the mo lai luot Check-in vi hoi vien dang co luot mo khac.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        INSERT INTO dbo.LUOT_CHECK_IN_DANG_MO (MaHV, MaCheckIn, MaCN, MaCua, ThoiGianVao)
        SELECT i.MaHV, i.MaCheckIn, i.MaCN, i.MaCua, i.ThoiGianVao
        FROM inserted i
        JOIN deleted d ON d.MaCheckIn = i.MaCheckIn
        WHERE d.ThoiGianRa IS NOT NULL AND i.ThoiGianRa IS NULL;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.4. TRG_DANG_KY_GOI_ImmutableFK
--  - Bao ve cac cot FK/phi chuan hoa (MaHV, MaGoi, MaLoaiDV, MaHD, MaCTHD)
--    khong bi sua sau khi da phat sinh DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_DANG_KY_GOI_ImmutableFK
ON dbo.DANG_KY_GOI
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(MaHV) OR UPDATE(MaGoi) OR UPDATE(MaLoaiDV) OR UPDATE(MaHD) OR UPDATE(MaCTHD)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaDK = i.MaDK
            WHERE i.MaHV <> d.MaHV
               OR i.MaGoi <> d.MaGoi
               OR i.MaLoaiDV <> d.MaLoaiDV
               OR i.MaHD <> d.MaHD
               OR i.MaCTHD <> d.MaCTHD
        )
        BEGIN
            RAISERROR (N'[RB06] Khong duoc sua MaHV, MaGoi, MaLoaiDV, MaHD hoac MaCTHD cua DANG_KY_GOI da tao.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;
END;
GO


-- ============================================================================
-- [SLICE 2 - TUAN: TRIGGERS GOI_DICH_VU, DON_NHAP_HANG, TON_KHO, LICH_HEN_PT]
-- (Placeholder cho TUAN-01)
-- ============================================================================


-- ============================================================================
-- [SLICE 3 - HIEU: TRIGGERS HOI_VIEN, NHAN_VIEN, LICH_SU_CONG_TAC, LUONG]
-- (Placeholder cho HIEU-01)
-- ============================================================================


-- ============================================================================
-- [SLICE 4 - TAI: TRIGGERS HOA_DON, CT_HOA_DON, LOYALTY]
-- (Placeholder cho TAI-01)
-- ============================================================================
