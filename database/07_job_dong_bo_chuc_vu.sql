-- Chạy riêng sau 04 bằng tài khoản triển khai có quyền tạo SQL Server Agent job.
-- Lịch mỗi phút theo giờ máy chủ, kể cả khi mốc hiệu lực nằm giữa hai lần chạy.
USE msdb;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @CSDL sysname = N'FitLifeHub_Physical_New';
DECLARE @TenJob sysname = @CSDL + N'_DongBoChucVu';
DECLARE @Lenh nvarchar(100) = N'EXEC dbo.usp_DongBoChucVuDenHan;';
DECLARE @JobId uniqueidentifier;

IF OBJECT_ID(QUOTENAME(@CSDL) + N'.dbo.usp_DongBoChucVuDenHan', N'P') IS NULL
    THROW 51530, N'Cần cài Slice 3 của 04 trên CSDL đích trước khi tạo job.', 1;

BEGIN TRY
    BEGIN TRANSACTION;
    SELECT @JobId = job_id FROM dbo.sysjobs WITH (UPDLOCK, HOLDLOCK) WHERE name = @TenJob;
    IF @JobId IS NULL
    BEGIN
        EXEC dbo.sp_add_job @job_name = @TenJob, @enabled = 1, @job_id = @JobId OUTPUT;
        EXEC dbo.sp_add_jobstep @job_id = @JobId, @step_name = N'ChucVuDenHan',
            @subsystem = N'TSQL', @database_name = @CSDL, @command = @Lenh,
            @retry_attempts = 2, @retry_interval = 1;
        EXEC dbo.sp_add_jobschedule @job_id = @JobId, @name = @TenJob, @enabled = 1,
            @freq_type = 4, @freq_interval = 1, @freq_subday_type = 4, @freq_subday_interval = 1,
            @active_start_time = 0, @active_end_time = 235959;
        EXEC dbo.sp_add_jobserver @job_id = @JobId, @server_name = N'(LOCAL)';
    END;

    -- Khi chạy lại, kiểm tra cả đích và lịch trước khi báo đã cài.
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.sysjobs AS j
        JOIN dbo.sysjobsteps AS b ON b.job_id = j.job_id AND b.step_id = j.start_step_id
        JOIN dbo.sysjobschedules AS js ON js.job_id = j.job_id
        JOIN dbo.sysschedules AS l ON l.schedule_id = js.schedule_id
        WHERE j.job_id = @JobId AND j.enabled = 1 AND b.database_name = @CSDL
          AND b.subsystem = N'TSQL' AND b.command = @Lenh AND l.enabled = 1
          AND l.freq_type = 4 AND l.freq_interval = 1
          AND l.freq_subday_type = 4 AND l.freq_subday_interval = 1
          AND l.active_start_time = 0 AND l.active_end_time = 235959
    )
        THROW 51531, N'Job cùng tên có cấu hình khác. Kiểm tra bước chạy và lịch trong SQL Server Agent.', 1;

    COMMIT TRANSACTION;
    SELECT @TenJob AS Job, @CSDL AS CSDL, @Lenh AS Lenh, 1 AS ChuKyPhut;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
