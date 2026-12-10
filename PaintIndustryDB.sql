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

/* Aggregate Inventory.Quantity and SalesOrderDetails.Quantity by (PaintID, PackSizeID) in 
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