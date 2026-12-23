-- 台股資料庫 SQL 分析（SQLite）

-- 問題 1：哪些產業的公司最多？
-- 發現：排除 369 筆沒有產業分類的資料後，電子零組件業最多（210 家），其次是半導體業（207 家）。
SELECT "產業別", COUNT(*) AS 家數
FROM stockList
WHERE "產業別" IS NOT NULL
GROUP BY "產業別"
ORDER BY "家數" DESC
LIMIT 10;

-- 問題 2：0050 每年的價格和成交金額有什麼變化？
-- 發現：2026 年平均每日成交金額最高（141.56 億元，資料到 12/21），約是 2025 年（43.87 億元）的 3.2 倍。
-- 0050 在 2025 年分割過，所以價格用還原價，交易量看成交金額（億元），不看成交股數。
SELECT strftime('%Y', date) AS 年份,
       COUNT(*) AS 交易天數,
       MAX("還原最高價") AS 最高價,
       MIN("還原最低價") AS 最低價,
       ROUND(AVG("成交金額")/100000000,2) AS 平均每日成交金額
FROM price
WHERE stock_id = '0050'
GROUP BY 年份
ORDER BY 年份;

-- 問題 3：2026 年 12 月公布的營收（11 月營收）中，半導體業前 10 名是哪些公司？
-- 發現：台積電 5,619.07 億元，約是第二名日月光投控（950.3 億元）的 5.9 倍，占前 10 名合計的 62%。
-- 營收原始單位是千元，除以 100000 換成億元。
SELECT r.stock_id, s."股票名稱", s."產業別",
       ROUND(r."當月營收" / 100000.0, 2) AS 當月營收
FROM monthly_revenue AS r
JOIN stockList AS s ON r.stock_id = s.stock_id
WHERE strftime('%Y-%m', r.date) = '2026-12'
AND s."產業別"='半導體業'
ORDER BY r."當月營收" DESC
LIMIT 10;

-- 問題 4a：2026 年 12 月公布的營收中，年增率最高的前 10 家公司是哪些？
-- 發現：前 10 名有 9 家是建材營造業，第一名高達 1,641,830%，多半來自去年同月營收太低。
SELECT r.stock_id, s."股票名稱", s."產業別",
       r."去年同月增減(%)" AS 年增率
FROM monthly_revenue AS r
JOIN stockList AS s ON r.stock_id = s.stock_id
WHERE strftime('%Y-%m', r.date) = '2026-12'
AND s."產業別" IS NOT NULL
ORDER BY "年增率" DESC
LIMIT 10;

-- 問題 4b：只看去年同月營收 1 億元以上的公司，排名會怎麼變？
-- 發現：建材營造業從 9 家降到 2 家，第一名變成台汽電（695.41%）。
-- 4a、4b 的公司、順序和數字都與 Power BI 儀表板一致。
SELECT r.stock_id, s."股票名稱", s."產業別",
       r."去年同月增減(%)" AS 年增率
FROM monthly_revenue AS r
JOIN stockList AS s ON r.stock_id = s.stock_id
WHERE strftime('%Y-%m', r.date) = '2026-12'
AND s."產業別" IS NOT NULL
AND r."去年當月營收">= 100000.0
ORDER BY "年增率" DESC
LIMIT 10;

-- 問題 5：2026 年 12 月公布的營收中，哪些產業有 10 家以上公司的去年同月營收達 1 億元？
-- 發現：共 28 個產業，電子零組件業（161 家）和半導體業（153 家）最多。建材營造業有 48 家，排第 10。
SELECT s."產業別", COUNT(*) AS 家數
FROM monthly_revenue AS r
JOIN stockList AS s ON r.stock_id = s.stock_id
WHERE strftime('%Y-%m', r.date) = '2026-12'
AND s."產業別" IS NOT NULL
AND r."去年當月營收" >= 100000
GROUP BY s."產業別"
HAVING COUNT(*) >= 10
ORDER BY "家數" DESC;

-- 問題 6：每個產業年增率最高的公司是哪一家？（去年同月營收 1 億元以上）
-- 發現：34 個產業各取一家。最高的是油電燃氣業的台汽電（695.41%），最低的是造紙工業的永豐實（16.36%）。
WITH ranked AS (
    SELECT s."產業別", s."股票名稱", r."去年同月增減(%)" AS 年增率,
           ROW_NUMBER() OVER (
               PARTITION BY s."產業別"
               ORDER BY r."去年同月增減(%)" DESC
           ) AS 名次
    FROM monthly_revenue AS r
    JOIN stockList AS s ON r.stock_id = s.stock_id
    WHERE strftime('%Y-%m',r.date) = '2026-12'
    AND s."產業別" IS NOT NULL
    AND r."去年當月營收">=100000.0
)
SELECT "產業別", "股票名稱", "年增率"
FROM ranked
WHERE 名次 = 1;

-- 問題 7：如果門檻不是 1 億元，結論會變嗎？
-- 發現：門檻設為 5,000 萬、1 億或 3 億元，前 10 名的建材營造業都降至 1 到 2 家，結論不變。
-- 1 億元保留 1,374 家（約 69%），3 億元只剩 842 家（約 42%）。
WITH thresholds(門檻_千元) AS (
    VALUES (0), (50000), (100000), (300000)
),
ranked AS (
    SELECT t.門檻_千元, s."產業別", r."去年同月增減(%)" AS 年增率,
           ROW_NUMBER() OVER (
               PARTITION BY t.門檻_千元
               ORDER BY r."去年同月增減(%)" DESC
           ) AS 名次
    FROM thresholds AS t
    JOIN monthly_revenue AS r ON r."去年當月營收" >= t.門檻_千元
    JOIN stockList AS s ON r.stock_id = s.stock_id
    WHERE strftime('%Y-%m', r.date) = '2026-12'
    AND s."產業別" IS NOT NULL
)
SELECT 門檻_千元 / 100000.0 AS 門檻_億元,
       COUNT(*) AS 符合家數,
       SUM(CASE WHEN 名次 <= 10 AND "產業別" = '建材營造業' THEN 1 ELSE 0 END) AS 前10名建材家數,
       MAX(年增率) AS 第1名年增率,
       MIN(CASE WHEN 名次 <= 10 THEN 年增率 END) AS 第10名年增率
FROM ranked
GROUP BY 門檻_千元
ORDER BY 門檻_千元;
