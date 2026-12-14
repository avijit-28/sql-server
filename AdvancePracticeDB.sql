USE tempdb;
GO

IF OBJECT_ID('dbo.PerfOrders', 'U') IS NOT NULL
    DROP TABLE dbo.PerfOrders;
GO

CREATE TABLE dbo.PerfOrders (
    OrderID     INT IDENTITY(1,1) PRIMARY KEY, -- Clustered Index on OrderID
    DealerID    INT NOT NULL,
    OrderDate   DATE NOT NULL,
    Status      VARCHAR(20) NOT NULL,
    TotalAmount DECIMAL(10,2) NOT NULL
);
GO

-- Insert 50,000 realistic rows in ~1 second
INSERT INTO dbo.PerfOrders (DealerID, OrderDate, Status, TotalAmount)
SELECT TOP (50000)
    ABS(CHECKSUM(NEWID())) % 500 + 1,                             -- DealerID 1..500
    DATEADD(DAY, -(ABS(CHECKSUM(NEWID())) % 730), '2026-12-14'),  -- Last 2 years
    CASE WHEN ABS(CHECKSUM(NEWID())) % 10 = 0 THEN 'Open' ELSE 'Closed' END,
    CAST((ABS(CHECKSUM(NEWID())) % 50000) / 10.0 + 100 AS DECIMAL(10,2))
FROM sys.all_objects AS a
CROSS JOIN sys.all_objects AS b;
GO

select * from dbo.PerfOrders

SET STATISTICS IO, TIME ON;

-- Baseline Query: Find all orders for DealerID = 42
SELECT OrderID, DealerID, OrderDate, TotalAmount
FROM dbo.PerfOrders
WHERE DealerID = 42;


--select count(*) from dbo.PerfOrders where DealerID = 42

SET STATISTICS IO, TIME OFF;



DROP INDEX IF EXISTS IX_PerfOrders_DealerID ON dbo.PerfOrders;
GO

CREATE NONCLUSTERED INDEX IX_PerfOrders_DealerID
ON dbo.PerfOrders (DealerID)
INCLUDE (OrderDate, TotalAmount);
GO

SET STATISTICS IO, TIME ON;

SELECT OrderID, DealerID, OrderDate, TotalAmount
FROM dbo.PerfOrders
WHERE DealerID = 42;

SET STATISTICS IO, TIME OFF;



CREATE NONCLUSTERED INDEX IX_PerfOrders_DealerID
ON dbo.PerfOrders (DealerID)
INCLUDE (OrderDate, TotalAmount)
WITH (DROP_EXISTING = ON);
GO

SET STATISTICS IO, TIME ON;

SELECT OrderID, DealerID, OrderDate, TotalAmount
FROM dbo.PerfOrders
WHERE DealerID = 42;

SET STATISTICS IO, TIME OFF;



CREATE NONCLUSTERED INDEX IX_PerfOrders_Dealer_Date
ON dbo.PerfOrders (DealerID, OrderDate) -- Equality (DealerID) first, Range (OrderDate) second!
INCLUDE (TotalAmount, Status);



CREATE NONCLUSTERED INDEX IX_PerfOrders_OrderDate
ON dbo.PerfOrders (OrderDate) INCLUDE (DealerID, TotalAmount);
GO

-- Index SCAN (reads all 50,000 rows!)
SELECT OrderID, DealerID, OrderDate, TotalAmount
FROM dbo.PerfOrders
WHERE YEAR(OrderDate) = 2026;

-- Index SEEK (reads only 2026 rows!)
SELECT OrderID, DealerID, OrderDate, TotalAmount
FROM dbo.PerfOrders
WHERE OrderDate >= '2026-01-01' AND OrderDate < '2027-01-01';


-- Create a quick index on Status (VARCHAR(20))
CREATE NONCLUSTERED INDEX IX_PerfOrders_Status
ON dbo.PerfOrders (Status);
GO

-- BAD: N'Open' is NVARCHAR, while Status is VARCHAR(20).
-- SQL Server has to convert EVERY row's Status from VARCHAR -> NVARCHAR!
SELECT COUNT(*)
FROM dbo.PerfOrders
WHERE Status = N'Open';

-- GOOD: 'Open' matches VARCHAR(20) -> clean Index Seek, no warning!
SELECT COUNT(*)
FROM dbo.PerfOrders
WHERE Status = 'Open';