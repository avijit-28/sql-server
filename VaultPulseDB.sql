USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.databases WHERE name = 'VaultPulseDB')
BEGIN
    CREATE DATABASE VaultPulseDB;
END
GO

USE VaultPulseDB;
GO

CREATE TABLE dbo.Customers (
    CustomerId INT IDENTITY(101, 1) PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    PANNumber VARCHAR(10) NOT NULL UNIQUE,       -- Duplicate PAN allowed nahi
    MobileNo VARCHAR(15) NOT NULL,
    KYCStatus VARCHAR(20) NOT NULL DEFAULT 'Verified' 
        CONSTRAINT CHK_Customers_KYCStatus CHECK (KYCStatus IN ('Verified', 'Pending', 'Rejected')),
    CreatedAt DATETIME NOT NULL DEFAULT GETDATE()
);

CREATE TABLE dbo.Accounts (
    AccountId INT IDENTITY(1, 1) PRIMARY KEY,
    AccountNumber VARCHAR(20) NOT NULL UNIQUE,   -- E.g. SB-1001-2026
    CustomerId INT NOT NULL 
        CONSTRAINT FK_Accounts_Customers FOREIGN KEY REFERENCES dbo.Customers(CustomerId),
    AccountType VARCHAR(20) NOT NULL 
        CONSTRAINT CHK_Accounts_AccountType CHECK (AccountType IN ('Savings', 'Current')),
    Balance DECIMAL(18, 2) NOT NULL DEFAULT 0.00,
    DailyWithdrawalLimit DECIMAL(18, 2) NOT NULL DEFAULT 50000.00,
    AccountStatus VARCHAR(20) NOT NULL DEFAULT 'Active' 
        CONSTRAINT CHK_Accounts_AccountStatus CHECK (AccountStatus IN ('Active', 'Frozen', 'Closed')),
    CONSTRAINT CHK_Accounts_Balance CHECK (Balance >= 0.00) -- Negative balance impossible
);

CREATE TABLE dbo.Transactions (
    TxnId INT IDENTITY(1001, 1) PRIMARY KEY,
    ReferenceNo VARCHAR(50) NOT NULL UNIQUE,    -- E.g. TXN-20261130-1001
    AccountId INT NOT NULL 
        CONSTRAINT FK_Transactions_SourceAccount FOREIGN KEY REFERENCES dbo.Accounts(AccountId),
    TargetAccountId INT NULL                    -- Null for Deposit/Withdrawal, Valid for Transfer
        CONSTRAINT FK_Transactions_TargetAccount FOREIGN KEY REFERENCES dbo.Accounts(AccountId),
    TxnType VARCHAR(20) NOT NULL 
        CONSTRAINT CHK_Transactions_TxnType CHECK (TxnType IN ('Deposit', 'Withdrawal', 'Transfer')),
    Amount DECIMAL(18, 2) NOT NULL 
        CONSTRAINT CHK_Transactions_Amount CHECK (Amount > 0.00),
    ClosingBalance DECIMAL(18, 2) NOT NULL,
    TxnDate DATETIME NOT NULL DEFAULT GETDATE(),
    ApprovalStatus VARCHAR(20) NOT NULL DEFAULT 'Posted' 
        CONSTRAINT CHK_Transactions_ApprovalStatus CHECK (ApprovalStatus IN ('Posted', 'Flagged', 'Reversed')),
    Remarks NVARCHAR(255) NULL
);