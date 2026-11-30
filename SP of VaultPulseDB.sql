USE VaultPulseDB;
GO

--====================================================================================================
CREATE OR ALTER PROCEDURE dbo.usp_UpdateTransactionReview
    @TxnId INT,
    @NewApprovalStatus VARCHAR(20), -- 'Posted', 'Reversed', 'Flagged'
    @NewRemarks NVARCHAR(255),
    @StatusCode INT OUTPUT,
    @StatusMessage VARCHAR(255) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @NewApprovalStatus NOT IN ('Posted', 'Reversed', 'Flagged')
    BEGIN
        SET @StatusCode = 1;
        SET @StatusMessage = 'Invalid approval status provided.';
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @CurrentStatus VARCHAR(20),
                @TxnType VARCHAR(20),
                @Amount DECIMAL(18, 2),
                @SourceAccountId INT,
                @TargetAccountId INT,
                @RefNo VARCHAR(50);

        SELECT 
            @CurrentStatus = ApprovalStatus,
            @TxnType = TxnType,
            @Amount = Amount,
            @SourceAccountId = AccountId,
            @TargetAccountId = TargetAccountId,
            @RefNo = ReferenceNo
        FROM dbo.Transactions WITH (UPDLOCK, HOLDLOCK)
        WHERE TxnId = @TxnId;

        IF @CurrentStatus IS NULL
        BEGIN
            SET @StatusCode = 1;
            SET @StatusMessage = 'Transaction not found in ledger.';
            ROLLBACK TRANSACTION;
            RETURN;
        END

        -- Agar status same hai, to sirf Remarks update karo
        IF @CurrentStatus = @NewApprovalStatus
        BEGIN
            UPDATE dbo.Transactions
            SET Remarks = @NewRemarks
            WHERE TxnId = @TxnId;

            COMMIT TRANSACTION;
            SET @StatusCode = 0;
            SET @StatusMessage = 'Remarks updated successfully.';
            RETURN;
        END

        -- Compensating Balance Restoration agar 'Reversed' kiya gaya:
        IF @NewApprovalStatus = 'Reversed'
        BEGIN
            IF @CurrentStatus = 'Reversed'
            BEGIN
                SET @StatusCode = 1;
                SET @StatusMessage = 'Transaction is already reversed.';
                ROLLBACK TRANSACTION;
                RETURN;
            END

            -- Reverse Deposit -> Account se wapas deduct karo
            IF @TxnType = 'Deposit'
            BEGIN
                UPDATE dbo.Accounts
                SET Balance = Balance - @Amount
                WHERE AccountId = @SourceAccountId;
            END
            -- Reverse Withdrawal -> Account me wapas refund karo
            ELSE IF @TxnType = 'Withdrawal'
            BEGIN
                UPDATE dbo.Accounts
                SET Balance = Balance + @Amount
                WHERE AccountId = @SourceAccountId;
            END
            -- Reverse Transfer -> Source ko refund karo, Target se wapas deduct karo
            ELSE IF @TxnType = 'Transfer'
            BEGIN
                UPDATE dbo.Accounts
                SET Balance = Balance + @Amount
                WHERE AccountId = @SourceAccountId;

                UPDATE dbo.Accounts
                SET Balance = Balance - @Amount
                WHERE AccountId = @TargetAccountId;
            END
        END

        -- Ledger row update karo
        UPDATE dbo.Transactions
        SET ApprovalStatus = @NewApprovalStatus,
            Remarks = @NewRemarks
        WHERE TxnId = @TxnId;

        COMMIT TRANSACTION;

        SET @StatusCode = 0;
        SET @StatusMessage = 'Supervisor review applied: Transaction ' + @RefNo + ' updated to ' + @NewApprovalStatus + '.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        SET @StatusCode = 2;
        SET @StatusMessage = 'Review update error: ' + ERROR_MESSAGE();
    END CATCH
END;
GO

--=================================================================================================================

CREATE OR ALTER PROCEDURE dbo.usp_DeleteOrVoidTransaction
    @TxnId INT,
    @StatusCode INT OUTPUT,
    @StatusMessage VARCHAR(255) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ApprovalStatus VARCHAR(20),
            @RefNo VARCHAR(50);

    SELECT 
        @ApprovalStatus = ApprovalStatus,
        @RefNo = ReferenceNo
    FROM dbo.Transactions
    WHERE TxnId = @TxnId;

    IF @ApprovalStatus IS NULL
    BEGIN
        SET @StatusCode = 1;
        SET @StatusMessage = 'Transaction record not found.';
        RETURN;
    END

    -- Business Rule: 'Posted' financial audit records CANNOT be deleted!
    IF @ApprovalStatus = 'Posted'
    BEGIN
        SET @StatusCode = 1;
        SET @StatusMessage = 'Financial Audit Violation: Posted transaction records (' + @RefNo + ') are immutable and cannot be deleted. Use Supervisor Reverse to compensate.';
        RETURN;
    END

    -- Flagged ya Reversed entry ko safe void / delete karo
    DELETE FROM dbo.Transactions
    WHERE TxnId = @TxnId;

    SET @StatusCode = 0;
    SET @StatusMessage = 'Transaction ' + @RefNo + ' has been safely voided from active ledger.';
END;
GO

--==================================================================================================

CREATE OR ALTER PROCEDURE dbo.usp_GetBranchSummary
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        ISNULL(SUM(CASE WHEN TxnType = 'Deposit' AND ApprovalStatus = 'Posted' THEN Amount ELSE 0 END), 0.00) AS TotalDeposits,
        ISNULL(SUM(CASE WHEN TxnType IN ('Withdrawal', 'Transfer') AND ApprovalStatus = 'Posted' THEN Amount ELSE 0 END), 0.00) AS TotalWithdrawals,
        ISNULL(SUM(CASE WHEN ApprovalStatus = 'Flagged' THEN 1 ELSE 0 END), 0) AS FlaggedCount,
        (SELECT COUNT(1) FROM dbo.Accounts WHERE AccountStatus = 'Active') AS ActiveAccountsCount
    FROM dbo.Transactions;
END;
GO


--====================================================================================

CREATE OR ALTER PROCEDURE dbo.usp_GetAccountsForTeller
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        a.AccountId,
        a.AccountNumber,
        a.AccountType,
        a.Balance,
        a.DailyWithdrawalLimit,
        a.AccountStatus,
        c.FullName AS CustomerName,
        c.PANNumber,
        -- Calculate remaining daily limit for today
        (a.DailyWithdrawalLimit - ISNULL((
            SELECT SUM(t.Amount)
            FROM dbo.Transactions t
            WHERE t.AccountId = a.AccountId
              AND t.TxnType IN ('Withdrawal', 'Transfer')
              AND t.ApprovalStatus IN ('Posted', 'Flagged')
              AND CAST(t.TxnDate AS DATE) = CAST(GETDATE() AS DATE)
        ), 0.00)) AS RemainingDailyLimit
    FROM dbo.Accounts a
    INNER JOIN dbo.Customers c ON a.CustomerId = c.CustomerId
    WHERE a.AccountStatus = 'Active'
    ORDER BY a.AccountNumber;
END;
GO

-- =============================================================================================================

CREATE OR ALTER PROCEDURE dbo.usp_ProcessTransaction
    @SourceAccountId INT,
    @TargetAccountId INT = NULL,
    @TxnType VARCHAR(20),       -- 'Deposit', 'Withdrawal', 'Transfer'
    @Amount DECIMAL(18, 2),
    @Remarks NVARCHAR(255) = NULL,
    @ReferenceNo VARCHAR(50) OUTPUT,
    @StatusCode INT OUTPUT,     -- 0 = Success, 1 = Business Rule Violation, 2 = Database Error
    @StatusMessage VARCHAR(255) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    
    SET @ReferenceNo = '';
    -- Initial parameter checks
    IF @Amount <= 0.00
    BEGIN
        SET @StatusCode = 1;
        SET @StatusMessage = 'Validation Error: Amount must be strictly greater than zero.';
        RETURN;
    END
    IF @TxnType NOT IN ('Deposit', 'Withdrawal', 'Transfer')
    BEGIN
        SET @StatusCode = 1;
        SET @StatusMessage = 'Validation Error: Invalid transaction type specified.';
        RETURN;
    END
    IF @TxnType = 'Transfer' AND (@TargetAccountId IS NULL OR @TargetAccountId = @SourceAccountId)
    BEGIN
        SET @StatusCode = 1;
        SET @StatusMessage = 'Validation Error: Target account must be selected and cannot be identical to source account.';
        RETURN;
    END
    BEGIN TRY
        BEGIN TRANSACTION;
        -- Step A: Fetch & Lock Source Account using UPDLOCK, HOLDLOCK
        DECLARE @SourceAccType VARCHAR(20),
                @SourceBalance DECIMAL(18, 2),
                @SourceDailyLimit DECIMAL(18, 2),
                @SourceStatus VARCHAR(20),
                @SourceAccNo VARCHAR(20);
        SELECT 
            @SourceAccType = AccountType,
            @SourceBalance = Balance,
            @SourceDailyLimit = DailyWithdrawalLimit,
            @SourceStatus = AccountStatus,
            @SourceAccNo = AccountNumber
        FROM dbo.Accounts WITH (UPDLOCK, HOLDLOCK)
        WHERE AccountId = @SourceAccountId;
        IF @SourceStatus IS NULL
        BEGIN
            SET @StatusCode = 1;
            SET @StatusMessage = 'Source account does not exist.';
            ROLLBACK TRANSACTION;
            RETURN;
        END
        IF @SourceStatus <> 'Active'
        BEGIN
            SET @StatusCode = 1;
            SET @StatusMessage = 'Source account (' + @SourceAccNo + ') is ' + @SourceStatus + '. Operations are blocked.';
            ROLLBACK TRANSACTION;
            RETURN;
        END
        -- Step B: Fetch & Lock Target Account (for Transfers)
        DECLARE @TargetBalance DECIMAL(18, 2),
                @TargetStatus VARCHAR(20),
                @TargetAccNo VARCHAR(20);
        IF @TxnType = 'Transfer'
        BEGIN
            SELECT 
                @TargetBalance = Balance,
                @TargetStatus = AccountStatus,
                @TargetAccNo = AccountNumber
            FROM dbo.Accounts WITH (UPDLOCK, HOLDLOCK)
            WHERE AccountId = @TargetAccountId;
            IF @TargetStatus IS NULL
            BEGIN
                SET @StatusCode = 1;
                SET @StatusMessage = 'Target beneficiary account does not exist.';
                ROLLBACK TRANSACTION;
                RETURN;
            END
            IF @TargetStatus <> 'Active'
            BEGIN
                SET @StatusCode = 1;
                SET @StatusMessage = 'Target account (' + @TargetAccNo + ') is ' + @TargetStatus + '. Transfers are not permitted.';
                ROLLBACK TRANSACTION;
                RETURN;
            END
        END
        -- Step C: Business Rules for Debits (Withdrawal & Transfer)
        IF @TxnType IN ('Withdrawal', 'Transfer')
        BEGIN
            -- 1. Daily Withdrawal Limit Validation
            DECLARE @TodayUtilized DECIMAL(18, 2) = 0.00;
            SELECT @TodayUtilized = ISNULL(SUM(Amount), 0.00)
            FROM dbo.Transactions WITH (NOLOCK)
            WHERE AccountId = @SourceAccountId
              AND TxnType IN ('Withdrawal', 'Transfer')
              AND ApprovalStatus IN ('Posted', 'Flagged')
              AND CAST(TxnDate AS DATE) = CAST(GETDATE() AS DATE);
            IF (@TodayUtilized + @Amount) > @SourceDailyLimit
            BEGIN
                SET @StatusCode = 1;
                SET @StatusMessage = 'Daily Limit Exceeded: Daily limit is ₹' + CONVERT(VARCHAR(20), @SourceDailyLimit, 1) + 
                                     ' (Today utilized: ₹' + CONVERT(VARCHAR(20), @TodayUtilized, 1) + 
                                     ', Attempted: ₹' + CONVERT(VARCHAR(20), @Amount, 1) + ').';
                ROLLBACK TRANSACTION;
                RETURN;
            END
            -- 2. Minimum Balance Validation (₹1,000 for Savings, ₹0 for Current)
            DECLARE @MinRequiredBalance DECIMAL(18, 2) = CASE WHEN @SourceAccType = 'Savings' THEN 1000.00 ELSE 0.00 END;
            IF (@SourceBalance - @Amount) < @MinRequiredBalance
            BEGIN
                SET @StatusCode = 1;
                SET @StatusMessage = 'Insufficient Funds: Current balance is ₹' + CONVERT(VARCHAR(20), @SourceBalance, 1) + 
                                     '. Maintaining minimum balance of ₹' + CONVERT(VARCHAR(20), @MinRequiredBalance, 1) + 
                                     ' is mandatory for ' + @SourceAccType + ' account.';
                ROLLBACK TRANSACTION;
                RETURN;
            END
        END
        -- Step D: Atomic Balance Updates
        DECLARE @NewSourceBalance DECIMAL(18, 2);
        IF @TxnType = 'Deposit'
            SET @NewSourceBalance = @SourceBalance + @Amount;
        ELSE
            SET @NewSourceBalance = @SourceBalance - @Amount;
        UPDATE dbo.Accounts
        SET Balance = @NewSourceBalance
        WHERE AccountId = @SourceAccountId;
        IF @TxnType = 'Transfer'
        BEGIN
            UPDATE dbo.Accounts
            SET Balance = Balance + @Amount
            WHERE AccountId = @TargetAccountId;
        END
        -- Step E: High-Value Transaction Flagging (> ₹50,000)
        DECLARE @ApprovalStatus VARCHAR(20) = 'Posted';
        IF @Amount > 50000.00
        BEGIN
            SET @ApprovalStatus = 'Flagged';
            SET @Remarks = ISNULL(@Remarks + ' | ', '') + 'High-value transaction (> ₹50,000) flagged for supervisor review.';
        END
        -- Step F: Unique Reference Number Generation
        SET @ReferenceNo = 'TXN-' + CONVERT(VARCHAR(8), GETDATE(), 112) + '-' + 
                           RIGHT('00' + CAST(DATEPART(HOUR, GETDATE()) AS VARCHAR(2)), 2) +
                           RIGHT('00' + CAST(DATEPART(MINUTE, GETDATE()) AS VARCHAR(2)), 2) +
                           RIGHT('00' + CAST(DATEPART(SECOND, GETDATE()) AS VARCHAR(2)), 2) + '-' +
                           RIGHT(CAST(ABS(CHECKSUM(NEWID())) AS VARCHAR(10)), 4);
        -- Step G: Ledger Entry Insertion
        INSERT INTO dbo.Transactions (
            ReferenceNo,
            AccountId,
            TargetAccountId,
            TxnType,
            Amount,
            ClosingBalance,
            TxnDate,
            ApprovalStatus,
            Remarks
        )
        VALUES (
            @ReferenceNo,
            @SourceAccountId,
            @TargetAccountId,
            @TxnType,
            @Amount,
            @NewSourceBalance,
            GETDATE(),
            @ApprovalStatus,
            @Remarks
        );
        COMMIT TRANSACTION;
        SET @StatusCode = 0;
        IF @ApprovalStatus = 'Flagged'
            SET @StatusMessage = 'Success: Transaction processed and FLAGGED for supervisor approval (Ref: ' + @ReferenceNo + ').';
        ELSE
            SET @StatusMessage = 'Success: Transaction posted successfully (Ref: ' + @ReferenceNo + '). Closing Balance: ₹' + CONVERT(VARCHAR(20), @NewSourceBalance, 1);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @StatusCode = 2;
        SET @StatusMessage = 'Database Error: ' + ERROR_MESSAGE();
    END CATCH
END;
GO

--=======================================================================================================

CREATE OR ALTER PROCEDURE dbo.usp_GetTransactions
    @AccountNumber VARCHAR(20) = NULL,
    @TxnType VARCHAR(20) = NULL,
    @ApprovalStatus VARCHAR(20) = NULL,
    @StartDate DATETIME = NULL,
    @EndDate DATETIME = NULL,
    @ReferenceNo VARCHAR(50) = NULL,
    @SortExpression VARCHAR(50) = 'TxnDate DESC'
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        t.TxnId,
        t.ReferenceNo,
        t.AccountId,
        sa.AccountNumber AS SourceAccountNumber,
        c.FullName AS CustomerName,
        t.TargetAccountId,
        ta.AccountNumber AS TargetAccountNumber,
        t.TxnType,
        t.Amount,
        t.ClosingBalance,
        t.TxnDate,
        t.ApprovalStatus,
        ISNULL(t.Remarks, '-') AS Remarks
    FROM dbo.Transactions t
    INNER JOIN dbo.Accounts sa ON t.AccountId = sa.AccountId
    INNER JOIN dbo.Customers c ON sa.CustomerId = c.CustomerId
    LEFT JOIN dbo.Accounts ta ON t.TargetAccountId = ta.AccountId
    WHERE (@AccountNumber IS NULL OR sa.AccountNumber LIKE '%' + @AccountNumber + '%' OR ta.AccountNumber LIKE '%' + @AccountNumber + '%')
      AND (@TxnType IS NULL OR @TxnType = 'All' OR t.TxnType = @TxnType)
      AND (@ApprovalStatus IS NULL OR @ApprovalStatus = 'All' OR t.ApprovalStatus = @ApprovalStatus)
      AND (@StartDate IS NULL OR t.TxnDate >= @StartDate)
      AND (@EndDate IS NULL OR t.TxnDate <= DATEADD(DAY, 1, @EndDate))
      AND (@ReferenceNo IS NULL OR t.ReferenceNo LIKE '%' + @ReferenceNo + '%')
    ORDER BY 
        CASE WHEN @SortExpression = 'TxnDate ASC' THEN t.TxnDate END ASC,
        CASE WHEN @SortExpression = 'TxnDate DESC' OR @SortExpression IS NULL THEN t.TxnDate END DESC,
        CASE WHEN @SortExpression = 'Amount ASC' THEN t.Amount END ASC,
        CASE WHEN @SortExpression = 'Amount DESC' THEN t.Amount END DESC,
        CASE WHEN @SortExpression = 'ReferenceNo ASC' THEN t.ReferenceNo END ASC,
        CASE WHEN @SortExpression = 'ReferenceNo DESC' THEN t.ReferenceNo END DESC;
END;
GO