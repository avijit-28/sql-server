/*--------------------------------------------------------------------------------
		Name : Avijit Pakhira
		Date : 10 Dec, 2026
		Goal : Assignment
---------------------------------------------------------------------------------*/

/* 1. PaintPrice table stores historical and upcoming MRP values keyed by (PaintID, PackSizeID) 
with an EffectiveFrom date. Write a T-SQL query that retrieves the exact MRP in effect on each 
SalesOrder.OrderDate for every line item in SalesOrderDetails (matching on PaintID and PackSizeID 
where EffectiveFrom <= OrderDate). If multiple price revisions share the same EffectiveFrom date on 
or before OrderDate, pick the latest PriceID.					*/



/* 2. Find all PaintProduct entries (PaintID, PaintName) that are available in every color present in 
the Color table (PaintColor acts as the junction table).			*/
SELECT
    pp.PaintID,
    pp.PaintName
FROM dbo.PaintProduct AS pp
INNER JOIN dbo.PaintColor AS pc
    ON pp.PaintID = pc.PaintID
INNER JOIN dbo.Color AS c
    ON pc.ColorID = c.ColorID

 /* 3. List every paint product (PaintID, PaintName) along with its CategoryName, 
 BaseTypeName, and FinishTypeName using INNER JOINs. Which products get excluded if 
 any of those foreign keys are NULL?                            */

 SELECT
    pp.PaintID,
    pp.PaintName,
    c.CategoryName,
    bt.BaseTypeName,
    ft.FinishTypeName
FROM dbo.PaintProduct AS pp
INNER JOIN dbo.Category AS c
    ON pp.CategoryID = c.CategoryID
INNER JOIN dbo.BaseType AS bt
    ON pp.BaseTypeID = bt.BaseTypeID
INNER JOIN dbo.FinishType AS ft
    ON pp.FinishTypeID = ft.FinishTypeID
ORDER BY
    pp.PaintID;


/* 4. Return each PaintName paired with every ColorName and ColorCode assigned to it via PaintColor. */

SELECT
    pp.PaintID,
    pp.PaintName,
    c.CategoryName,
    bt.BaseTypeName,
    ft.FinishTypeName
FROM dbo.PaintProduct AS pp
INNER JOIN dbo.Category AS c
    ON pp.CategoryID = c.CategoryID
INNER JOIN dbo.BaseType AS bt
    ON pp.BaseTypeID = bt.BaseTypeID
INNER JOIN dbo.FinishType AS ft
    ON pp.FinishTypeID = ft.FinishTypeID
ORDER BY
    pp.PaintID;

/* 5. List all raw materials (MaterialID, MaterialName, Unit) along with any vendors (VendorName, City, Rate) 
that supply them, including raw materials that currently have no vendor in VendorMaterial. */

SELECT
    rm.MaterialID,
    rm.MaterialName,
    rm.Unit,
    v.VendorName,
    v.City,
    vm.Rate
FROM dbo.RawMaterial AS rm
LEFT JOIN dbo.VendorMaterial AS vm
    ON rm.MaterialID = vm.MaterialID
LEFT JOIN dbo.Vendor AS v
    ON vm.VendorID = v.VendorID
ORDER BY
    rm.MaterialID,
    v.VendorName;


/* 6.For each ProductionBatch (BatchID, PaintID, PlantID, BatchDate, QuantityProduced), 
join PaintPrice on PaintID where PaintPrice.EffectiveFrom <= ProductionBatch.BatchDate to 
see all historical/current price rows active on or before the batch date.           */


SELECT
    pb.BatchID,
    pb.PaintID,
    pb.PlantID,
    pb.BatchDate,
    pb.QuantityProduced,
    pp.PriceID,
    pp.PackSizeID,
    pp.EffectiveFrom,
    pp.MRP
FROM dbo.ProductionBatch AS pb
INNER JOIN dbo.PaintPrice AS pp
    ON pb.PaintID = pp.PaintID
   AND pp.EffectiveFrom <= pb.BatchDate
ORDER BY
    pb.BatchID,
    pp.MRP DESC;
    

/* 7. Generate every possible (PaintID, PackSizeID) combination using a CROSS JOIN, 
and LEFT JOIN to PaintPrice to spot combinations that have never been priced in PaintPrice.  */

SELECT
    pp.PaintID,
    pp.PaintName,
    ps.PackSizeID
FROM dbo.PaintProduct AS pp
CROSS JOIN dbo.PackSize AS ps
LEFT JOIN dbo.PaintPrice AS pr
    ON pr.PaintID = pp.PaintID
   AND pr.PackSizeID = ps.PackSizeID
WHERE pr.PriceID IS NULL
ORDER BY
    pp.PaintID,
    ps.PackSizeID DESC;

/* 9. Aggregate Inventory.Quantity and SalesOrderDetails.Quantity by (PaintID, PackSizeID) in 
two separate CTEs, then combine them with a FULL OUTER JOIN so you can see combinations that 
exist only in inventory, only in sales order details, or in both.  */

WITH InventoryAgg AS (
    SELECT
        PaintID,
        PackSizeID,
        SUM(Quantity) AS TotalInventoryQty
    FROM dbo.Inventory
    GROUP BY
        PaintID,
        PackSizeID
),
SalesAgg AS (
    SELECT
        PaintID,
        PackSizeID,
        SUM(Quantity) AS TotalSalesQty
    FROM dbo.SalesOrderDetails
    GROUP BY
        PaintID,
        PackSizeID
)
SELECT
    COALESCE(i.PaintID, s.PaintID)       AS PaintID,
    COALESCE(i.PackSizeID, s.PackSizeID) AS PackSizeID,
    ISNULL(i.TotalInventoryQty, 0)       AS TotalInventoryQty,
    ISNULL(s.TotalSalesQty, 0)           AS TotalSalesQty,
    CASE
        WHEN i.PaintID IS NOT NULL AND s.PaintID IS NOT NULL THEN 'Both'
        WHEN i.PaintID IS NOT NULL AND s.PaintID IS NULL     THEN 'Inventory Only'
        ELSE 'Sales Order Only'
    END AS MatchStatus
FROM InventoryAgg AS i
FULL OUTER JOIN SalesAgg AS s
    ON i.PaintID = s.PaintID
   AND i.PackSizeID = s.PackSizeID
ORDER BY
    PaintID,
    PackSizeID;

--------------------------------------------------------------------------------------------------

/* 10. Find all (DealerName, City, PaintName, SizeInLiters, OrderDate, Quantity, Price) records where 
a dealer ordered a paint product that belongs to a Category with 'Exterior' in its CategoryName and uses 
a FinishType other than 'Matte'. Ensure every join is strictly inner so only complete, valid records are 
returned.                                                                   */

SELECT
    d.DealerName,
    d.City,
    c.CategoryID,
    pp.PaintName,
    ps.SizeInLiters,
    so.OrderDate,
    sod.Quantity,
    sod.Price
FROM dbo.SalesOrder AS so
INNER JOIN dbo.Dealer AS d
    ON so.DealerID = d.DealerID
INNER JOIN dbo.SalesOrderDetails AS sod
    ON so.OrderID = sod.OrderID
INNER JOIN dbo.PaintProduct AS pp
    ON sod.PaintID = pp.PaintID
INNER JOIN dbo.PackSize AS ps
    ON sod.PackSizeID = ps.PackSizeID
INNER JOIN dbo.Category AS c
    ON pp.CategoryID = c.CategoryID
INNER JOIN dbo.FinishType AS ft
    ON pp.FinishTypeID = ft.FinishTypeID
WHERE c.CategoryName = 'Exterior'
  AND ft.FinishTypeName <> 'Matte'

/* 11. Identify all PaintProducts (PaintID, PaintName) that have been produced in at least 
one ProductionBatch, have at least one assigned color in PaintColor, yet have zero matching rows in 
Inventory across all dealers.                   */  

SELECT DISTINCT
    pp.PaintID,
    pp.PaintName
FROM dbo.PaintProduct AS pp
INNER JOIN dbo.ProductionBatch AS pb
    ON pp.PaintID = pb.PaintID
INNER JOIN dbo.PaintColor AS pc
    ON pp.PaintID = pc.PaintID
LEFT JOIN dbo.Inventory AS i
    ON pp.PaintID = i.PaintID
WHERE i.PaintID IS not NULL
ORDER BY
    pp.PaintID;


 /* 12. Using a self-join on Dealer, pair distinct dealers located in the same City 
 (d1.DealerID < d2.DealerID) and return their names, city, and each dealer's count of SalesOrders 
 (including 0 if a dealer has no orders).                       */

 WITH DealerOrderCounts AS (
    SELECT
        d.DealerID,
        d.DealerName,
        d.City,
        COUNT(so.OrderID) AS OrderCount
    FROM dbo.Dealer AS d
    LEFT JOIN dbo.SalesOrder AS so
        ON d.DealerID = so.DealerID
    GROUP BY
        d.DealerID,
        d.DealerName,
        d.City
)
SELECT
    d1.DealerName AS Dealer1Name,
    d2.DealerName AS Dealer2Name,
    d1.City,
    d1.OrderCount AS Dealer1OrderCount,
    d2.OrderCount AS Dealer2OrderCount
FROM DealerOrderCounts AS d1
INNER JOIN DealerOrderCounts AS d2
    ON d1.City = d2.City
   AND d1.DealerID < d2.DealerID
ORDER BY
    d1.City,
    d1.DealerName,
    d2.DealerName;

/* 13. Join SalesOrder with ProductionBatch (via SalesOrderDetails and PaintProduct) where a batch 
of the same PaintID was produced within 30 days before the order date (pb.BatchDate BETWEEN 
DATEADD(DAY, -30, so.OrderDate) AND so.OrderDate). Return the order ID, paint name, order date, 
batch date, and day gap.                    */

SELECT
    so.OrderID,
    pp.PaintName,
    so.OrderDate,
    pb.BatchID,
    pb.BatchDate,
    DATEDIFF(DAY, pb.BatchDate, so.OrderDate) AS DayGap
FROM dbo.SalesOrder AS so
INNER JOIN dbo.SalesOrderDetails AS sod
    ON so.OrderID = sod.OrderID
INNER JOIN dbo.PaintProduct AS pp
    ON sod.PaintID = pp.PaintID
INNER JOIN dbo.ProductionBatch AS pb
    ON pp.PaintID = pb.PaintID
   AND pb.BatchDate BETWEEN DATEADD(DAY, -30, so.OrderDate) AND so.OrderDate
ORDER BY
    so.OrderID,
    pp.PaintName,
    pb.BatchDate DESC;


/* 14. Join PaintProduct and PackSize using CROSS JOIN, then LEFT JOIN to PaintPrice using a 
composite condition (PaintID, PackSizeID, and EffectiveFrom <= '2026-12-10'). Return all combinations 
and label whether a valid price existed on or before '2026-12-10'.      */

SELECT
    pp.PaintID,
    pp.PaintName,
    ps.PackSizeID,
    ps.SizeInLiters,
    CASE
        WHEN COUNT(pr.PriceID) > 0 THEN 'Valid Price Existed'
        ELSE 'No Valid Price'
    END AS PriceStatus
FROM dbo.PaintProduct AS pp
CROSS JOIN dbo.PackSize AS ps
LEFT JOIN dbo.PaintPrice AS pr
    ON pr.PaintID = pp.PaintID
   AND pr.PackSizeID = ps.PackSizeID
   AND pr.EffectiveFrom <= '2026-12-10'
GROUP BY
    pp.PaintID,
    pp.PaintName,
    ps.PackSizeID,
    ps.SizeInLiters
ORDER BY
    pp.PaintID,
    ps.PackSizeID;

/* 15. Join Complaint, SalesOrder, and Dealer so that for each Dealer who has at least one complaint, 
you return only their most recent complaint (ordered by ComplaintDate DESC, ComplaintID DESC).  */

WITH RankedComplaints AS (
    SELECT
        d.DealerID,
        d.DealerName,
        d.City,
        so.OrderID,
        so.OrderDate,
        c.ComplaintID,
        c.ComplaintDate,
        ROW_NUMBER() OVER (
            PARTITION BY d.DealerID
            ORDER BY c.ComplaintDate DESC, c.ComplaintID DESC
        ) AS rn
    FROM dbo.Complaint AS c
    INNER JOIN dbo.SalesOrder AS so
        ON c.OrderID = so.OrderID
    INNER JOIN dbo.Dealer AS d
        ON so.DealerID = d.DealerID
)
SELECT
    DealerID,
    DealerName,
    City,
    OrderID,
    OrderDate,
    ComplaintID,
    ComplaintDate
FROM RankedComplaints
WHERE rn = 1
ORDER BY
    DealerID;

/* 16. Compute SUM(Quantity * Price) per OrderID from SalesOrderDetails and compare it 
against SalesOrder.TotalAmount using a FULL OUTER JOIN on OrderID, surfacing any orders with a 
discrepancy (ABS(HeaderTotal - DetailTotal) > 0.01), missing header, or missing details.  */

WITH DetailTotals AS (
    SELECT
        OrderID,
        SUM(Quantity * Price) AS DetailTotal
    FROM dbo.SalesOrderDetails
    GROUP BY OrderID
)
SELECT
    COALESCE(so.OrderID, dt.OrderID) AS OrderID,
    so.TotalAmount                   AS HeaderTotal,
    dt.DetailTotal                   AS DetailTotal,
    CASE
        WHEN so.OrderID IS NULL THEN 'Missing Header'
        WHEN dt.OrderID IS NULL THEN 'Missing Details'
        ELSE 'Amount Discrepancy'
    END AS IssueType
FROM dbo.SalesOrder AS so
FULL OUTER JOIN DetailTotals AS dt
    ON so.OrderID = dt.OrderID
WHERE so.OrderID IS NULL
   OR dt.OrderID IS NULL
   OR ABS(so.TotalAmount - dt.DetailTotal) > 0.01
ORDER BY
    OrderID;

/* 17. Join Vendor and Plant where Vendor.City = Plant.Location, and LEFT JOIN 
VendorMaterial + RawMaterial so you see every local vendor–plant city match along with any materials 
that vendor supplies (or NULLs if the vendor supplies no materials yet). */

SELECT
    p.PlantID,
    p.PlantName,
    p.Location,
    v.VendorID,
    v.VendorName,
    v.City,
    rm.MaterialID,
    rm.MaterialName,
    rm.Unit,
    vm.Rate
FROM dbo.Vendor AS v
INNER JOIN dbo.Plant AS p
    ON v.City = p.Location
LEFT JOIN dbo.VendorMaterial AS vm
    ON v.VendorID = vm.VendorID
LEFT JOIN dbo.RawMaterial AS rm
    ON vm.MaterialID = rm.MaterialID
ORDER BY
    p.Location,
    p.PlantName,
    v.VendorName,
    rm.MaterialName;

/* 18.  Join Complaint, SalesOrder, and Dealer so that for each Dealer who has at least one 
complaint, you return only their most recent complaint (ordered by ComplaintDate DESC, ComplaintID DESC). */


WITH RankedComplaints AS (
    SELECT
        d.DealerID,
        d.DealerName,
        d.City,
        so.OrderID,
        so.OrderDate,
        c.ComplaintID,
        c.ComplaintDate,
        ROW_NUMBER() OVER (
            PARTITION BY d.DealerID
            ORDER BY c.ComplaintDate DESC, c.ComplaintID DESC
        ) AS rn
    FROM dbo.Complaint AS c
    INNER JOIN dbo.SalesOrder AS so
        ON c.OrderID = so.OrderID
    INNER JOIN dbo.Dealer AS d
        ON so.DealerID = d.DealerID
)
SELECT
    DealerID,
    DealerName,
    City,
    OrderID,
    OrderDate,
    ComplaintID,
    ComplaintDate
FROM RankedComplaints
WHERE rn = 1

/* 19. Find distinct SalesOrders (OrderID, OrderDate, DealerName, TotalAmount) that include at least 
one line item belonging to the 'Interior' category (CategoryName = 'Interior'). */

SELECT DISTINCT
    so.OrderID,
    so.OrderDate,
    d.DealerName,
    so.TotalAmount
FROM dbo.SalesOrder AS so
INNER JOIN dbo.Dealer AS d
    ON so.DealerID = d.DealerID
INNER JOIN dbo.SalesOrderDetails AS sod
    ON so.OrderID = sod.OrderID
INNER JOIN dbo.PaintProduct AS pp
        ON sod.PaintID = pp.PaintID
    INNER JOIN dbo.Category AS c
        ON pp.CategoryID = c.CategoryID
    WHERE sod.OrderID = so.OrderID
      AND c.CategoryName = 'Interior'


/* 20. Find all Vendors (VendorID, VendorName, City) who supply at least 2 distinct raw 
materials in VendorMaterial, along with their count of supplied materials and average Rate.         */

SELECT
    v.VendorID,
    v.VendorName,
    v.City,
    COUNT(DISTINCT vm.MaterialID) AS MaterialCount,
    AVG(vm.Rate) AS AvgRate
FROM dbo.Vendor AS v
INNER JOIN dbo.VendorMaterial AS vm
    ON v.VendorID = vm.VendorID
GROUP BY
    v.VendorID,
    v.VendorName,
    v.City
HAVING
    COUNT(DISTINCT vm.MaterialID) >= 2
ORDER BY
    MaterialCount DESC, V.VendorID;


/* 21. For each row in SalesOrderDetails, join PaintProduct, PackSize, and a subquery/CTE 
giving the highest PriceID per (PaintID, PackSizeID) in PaintPrice to compare billed Price 
against that MRP.       */

WITH LatestPrice AS (
    SELECT
        PriceID,
        PaintID,
        PackSizeID,
        EffectiveFrom,
        MRP,
        ROW_NUMBER() OVER (
            PARTITION BY PaintID, PackSizeID
            ORDER BY PriceID DESC
        ) AS rn
    FROM dbo.PaintPrice
)
SELECT
    sod.OrderID,
    sod.OrderDetailID,
    pp.PaintName,
    ps.SizeInLiters,
    sod.Quantity,
    sod.Price              AS BilledPrice,
    lp.PriceID             AS LatestPriceID,
    lp.MRP                 AS LatestMRP,
    (sod.Price - lp.MRP)   AS PriceDifference,
    CASE
        WHEN lp.MRP IS NULL      THEN 'No MRP Found'
        WHEN sod.Price = lp.MRP  THEN 'Matches MRP'
        WHEN sod.Price > lp.MRP  THEN 'Above MRP'
        ELSE 'Below MRP'
    END AS ComparisonStatus
FROM dbo.SalesOrderDetails AS sod
INNER JOIN dbo.PaintProduct AS pp
    ON sod.PaintID = pp.PaintID
INNER JOIN dbo.PackSize AS ps
    ON sod.PackSizeID = ps.PackSizeID
LEFT JOIN LatestPrice AS lp
    ON sod.PaintID = lp.PaintID
   AND sod.PackSizeID = lp.PackSizeID
   AND lp.rn = 1
ORDER BY
    sod.OrderID,
    sod.OrderDetailID;


/* 22. Using a self-join on PaintPrice for the same PaintID (and same EffectiveFrom date), 
find pairs where one pack size has a strictly higher MRP than another pack size (p1.MRP > p2.MRP), 
and join PaintProduct and PackSize to display readable names and sizes.     */

SELECT
    pp.PaintID,
    pp.PaintName,
    p1.EffectiveFrom,
    ps1.SizeInLiters       AS HigherPackSizeLiters,
    p1.MRP                 AS HigherMRP,
    ps2.SizeInLiters       AS LowerPackSizeLiters,
    p2.MRP                 AS LowerMRP,
    (p1.MRP - p2.MRP)      AS MRPDifference
FROM dbo.PaintPrice AS p1
INNER JOIN dbo.PaintPrice AS p2
    ON p1.PaintID = p2.PaintID
   AND p1.EffectiveFrom = p2.EffectiveFrom
   AND p1.PackSizeID <> p2.PackSizeID
   AND p1.MRP > p2.MRP
INNER JOIN dbo.PaintProduct AS pp
    ON p1.PaintID = pp.PaintID
INNER JOIN dbo.PackSize AS ps1
    ON p1.PackSizeID = ps1.PackSizeID
INNER JOIN dbo.PackSize AS ps2
    ON p2.PackSizeID = ps2.PackSizeID
ORDER BY
    pp.PaintName,
    p1.EffectiveFrom 