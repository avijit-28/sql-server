--create database PracticeDB;
--use PracticeDB;

-- 1. Physical Depots / Branches
CREATE TABLE dbo.Depots (
    DepotID INT IDENTITY(1,1) PRIMARY KEY,
    DepotCode VARCHAR(20) NOT NULL UNIQUE,
    DepotName NVARCHAR(100) NOT NULL,
    Location NVARCHAR(255) NULL,
    IsActive BIT NOT NULL DEFAULT 1,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);

-- 2. System Roles (e.g., SuperAdmin, DepotManager, SalesRep, Operator)
CREATE TABLE dbo.Roles (
    RoleID INT IDENTITY(1,1) PRIMARY KEY,
    RoleName VARCHAR(50) NOT NULL UNIQUE
);

-- 3. Users (Login Credentials & Profile)
CREATE TABLE dbo.Users (
    UserID INT IDENTITY(1,1) PRIMARY KEY,
    Username VARCHAR(50) NOT NULL UNIQUE,
    Email NVARCHAR(150) NOT NULL UNIQUE,
    PasswordHash NVARCHAR(255) NOT NULL, -- Store salted hash (BCrypt/Argon2), never plain text
    FullName NVARCHAR(100) NOT NULL,
    IsActive BIT NOT NULL DEFAULT 1,
    LastLoginAt DATETIME2 NULL,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);

-- 4. Territories (Each territory belongs to one Depot)
CREATE TABLE dbo.Territories (
    TerritoryID INT IDENTITY(1,1) PRIMARY KEY,
    DepotID INT NOT NULL FOREIGN KEY REFERENCES dbo.Depots(DepotID),
    TerritoryCode VARCHAR(20) NOT NULL UNIQUE,
    TerritoryName NVARCHAR(100) NOT NULL,
    IsActive BIT NOT NULL DEFAULT 1,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Depot_Territory UNIQUE (DepotID, TerritoryName)
);

-- 5. User-to-Depot & Role Mapping (Which depots a user can log into, and their role there)
CREATE TABLE dbo.UserDepots (
    UserDepotID INT IDENTITY(1,1) PRIMARY KEY,
    UserID INT NOT NULL FOREIGN KEY REFERENCES dbo.Users(UserID),
    DepotID INT NOT NULL FOREIGN KEY REFERENCES dbo.Depots(DepotID),
    RoleID INT NOT NULL FOREIGN KEY REFERENCES dbo.Roles(RoleID),
    IsDefault BIT NOT NULL DEFAULT 0,
    AssignedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_User_Depot UNIQUE (UserID, DepotID)
);

-- 6. User-to-Territory Mapping (For field sales reps covering specific areas)
CREATE TABLE dbo.UserTerritories (
    UserTerritoryID INT IDENTITY(1,1) PRIMARY KEY,
    UserID INT NOT NULL FOREIGN KEY REFERENCES dbo.Users(UserID),
    TerritoryID INT NOT NULL FOREIGN KEY REFERENCES dbo.Territories(TerritoryID),
    EffectiveFrom DATE NOT NULL DEFAULT CAST(SYSUTCDATETIME() AS DATE),
    EffectiveTo DATE NULL,
    IsActive BIT NOT NULL DEFAULT 1,
    CONSTRAINT UQ_User_Territory UNIQUE (UserID, TerritoryID, EffectiveFrom)
);

-- 7. Master Customer Directory
CREATE TABLE dbo.Customers (
    CustomerID INT IDENTITY(1,1) PRIMARY KEY,
    CustomerCode VARCHAR(20) NOT NULL UNIQUE,
    CustomerName NVARCHAR(150) NOT NULL,
    ContactPerson NVARCHAR(100) NULL,
    Phone VARCHAR(20) NOT NULL,
    Email NVARCHAR(150) NULL,
    GSTNumber VARCHAR(20) NULL,
    BillingAddress NVARCHAR(500) NULL,
    CreditLimit DECIMAL(18, 2) NOT NULL DEFAULT 0.00,
    IsActive BIT NOT NULL DEFAULT 1,
    CreatedByUserID INT NOT NULL FOREIGN KEY REFERENCES dbo.Users(UserID),
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);

-- 8. Customer-to-Depot & Territory Mapping
CREATE TABLE dbo.DepotCustomers (
    DepotCustomerID INT IDENTITY(1,1) PRIMARY KEY,
    DepotID INT NOT NULL FOREIGN KEY REFERENCES dbo.Depots(DepotID),
    CustomerID INT NOT NULL FOREIGN KEY REFERENCES dbo.Customers(CustomerID),
    TerritoryID INT NOT NULL FOREIGN KEY REFERENCES dbo.Territories(TerritoryID),
    IsActive BIT NOT NULL DEFAULT 1,
    AssignedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Depot_Customer UNIQUE (DepotID, CustomerID)
);


