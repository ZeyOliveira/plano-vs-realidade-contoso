-- Ato 3: O excesso sobre o plano virou margem?
-- Definição usada em todo o Ato: margem = vendas - devoluções - custo (TotalCost como registrado), em % das vendas.
-- GrossMarginQuota, da tabela de metas, é a mesma conta (verificado no [28]).


-- [22] Estrutura de FactSales e FactOnlineSales
-- Faz: lista as colunas e os tipos das duas tabelas de venda.
-- Resultado: FactSales tem as colunas necessárias (ReturnAmount, DiscountAmount, TotalCost).
-- Conclusão: FactOnlineSales é um fato separado (tem CustomerKey e SalesOrderNumber); não somar com FactSales
--            sem entender a relação entre as duas (ver [25]).
SELECT TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME IN ('FactSales', 'FactOnlineSales')
ORDER BY TABLE_NAME, ORDINAL_POSITION;




-- [23] Período dos fatos de venda
-- Faz: conta linhas, primeira/última data, datas distintas e dias corridos do período em FactSales e FactOnlineSales.
-- Resultado: as duas tabelas cobrem 01/01/2007 a 31/12/2009, com 1.096 datas distintas e 1.096 dias no período.
--            FactSales tem 3.406.089 linhas; FactOnlineSales tem 12.627.608 (~3,7x).
-- Conclusão: as duas têm venda em todos os dias do período, sem lacunas. FactSales é a base do Ato 3; o motivo de
--            FactOnlineSales ficar fora está no [25].
SELECT
    'FactSales' AS Tabela,
    COUNT(*) AS Linhas,
    MIN(DateKey) AS DataMin,
    MAX(DateKey) AS DataMax,
    COUNT(DISTINCT DateKey) AS DatasDistintas,
    DATEDIFF(DAY, MIN(DateKey), MAX(DateKey)) + 1 AS DiasNoPeriodo
FROM FactSales
UNION ALL
SELECT
    'FactOnlineSales',
    COUNT(*),
    MIN(DateKey),
    MAX(DateKey),
    COUNT(DISTINCT DateKey),
    DATEDIFF(DAY, MIN(DateKey), MAX(DateKey)) + 1
FROM FactOnlineSales;




-- [24] Moedas e totais financeiros de FactSales
-- Faz: totais de venda, desconto, devolução e custo por CurrencyKey.
-- Resultado: só existe CurrencyKey = 1 (3.406.089 linhas). Vendas 12,41 bi; descontos 0,20 bi;
--            devoluções 0,16 bi; custo 5,36 bi.
-- Conclusão: com uma única moeda, as somas de FactSales são diretas. A equivalência com o Actual do Ato 2 é
--            conferida por ano no [25]; como ReturnAmount e TotalCost são calculados, no [26].
SELECT CurrencyKey,
       COUNT(*) AS Linhas,
       SUM(SalesAmount) AS Vendas,
       SUM(DiscountAmount) AS Descontos,
       SUM(ReturnAmount) AS Devolucoes,
       SUM(TotalCost) AS Custo
FROM FactSales
GROUP BY CurrencyKey
ORDER BY CurrencyKey;




-- [25] FactSales fecha com o Actual da tabela de metas?
-- Faz: compara, por ano, a soma de SalesAmount (FactSales) com a de SalesAmountQuota do Actual (ScenarioKey = 1).
-- Resultado: diferença 0,00 em 2007, 2008 e 2009 (4,56 bi, 4,11 bi e 3,74 bi; total 12,41 bi).
-- Conclusão: as vendas do Actual do Ato 2 são as vendas de FactSales. Conferido por ano; por categoria, a margem confere
--            no [29]; por canal e loja não foi testado. A margem total é conferida no [28].
--            Como o Actual fecha só com FactSales, FactOnlineSales (12,6 mi de linhas, [23]) não é somada a ele e
--            fica fora do escopo do Ato 3. A relação dela com FactSales não foi investigada; por isso o realizado
--            deste projeto é FactSales, e não "as vendas totais da empresa".
;WITH Vendas AS (
    SELECT
		YEAR(DateKey) AS Ano,
		SUM(SalesAmount) AS VendasFact
    FROM FactSales
    GROUP BY YEAR(DateKey)
),
Actual AS (
    SELECT
		YEAR(DateKey) AS Ano,
		SUM(SalesAmountQuota) AS ActualQuota
    FROM FactSalesQuota
    WHERE ScenarioKey = 1
    GROUP BY YEAR(DateKey)
)
SELECT v.Ano, v.VendasFact, a.ActualQuota, v.VendasFact - a.ActualQuota AS Diferenca
FROM Vendas AS v
JOIN Actual
	AS a ON a.Ano = v.Ano
ORDER BY v.Ano;




-- [26] Como TotalCost e ReturnAmount são calculados, e quanto isso pesa?
-- Faz: separa as linhas com e sem devolução e confere, em cada grupo, se a devolução e o custo seguem fórmulas simples;
--      compara o custo registrado com o custo pela quantidade vendida (bruto) e pela quantidade líquida de devolução.
-- Resultado: sem devolução (2.925.146 linhas): TotalCost = UnitCost x SalesQuantity em todas (4,55 bi).
--            Com devolução (480.943 linhas): TotalCost foge da fórmula bruta em 319.080 linhas e da líquida em 166.830;
--            custo registrado 814,9 mi, entre o líquido (799,3 mi) e o bruto (866,3 mi).
--            ReturnAmount = UnitPrice x ReturnQuantity em todas as linhas, e nenhuma devolve mais do que vendeu.
-- Conclusão: a devolução é valorizada a preço cheio (UnitPrice, sem desconto). A divergência do custo existe só nas
--            linhas com devolução: o custo registrado ora exclui as peças devolvidas, ora não, e a causa não foi
--            encontrada (ano e canal não explicam, [A1]; ETLLoadID e PromotionKey não foram testados).
--            Usar TotalCost como registrado. Somando os dois grupos e usando os totais do [24], a escolha entre as
--            convenções move o custo total em 1,25% e a margem em ~0,5 p.p. (55,1% bruto; 55,5% registrado;
--            55,6% líquido).
SELECT
    CASE WHEN ReturnQuantity > 0 THEN 'Com devolucao' ELSE 'Sem devolucao' END AS Grupo,
    COUNT(*) AS Linhas,
    SUM(CASE WHEN TotalCost <> UnitCost * SalesQuantity THEN 1 ELSE 0 END) AS FogeBruta,
    SUM(CASE WHEN TotalCost <> UnitCost * (SalesQuantity - ReturnQuantity) THEN 1 ELSE 0 END) AS FogeLiquida,
    SUM(TotalCost) AS CustoReal,
    SUM(UnitCost * SalesQuantity) AS CustoBruto,
    SUM(UnitCost * (SalesQuantity - ReturnQuantity)) AS CustoLiquido,
    SUM(CASE WHEN ReturnAmount <> UnitPrice * ReturnQuantity THEN 1 ELSE 0 END) AS DevolucaoFogeDoPrecoCheio,
    SUM(CASE WHEN ReturnQuantity > SalesQuantity THEN 1 ELSE 0 END) AS DevolveuMaisQueVendeu
FROM FactSales
GROUP BY CASE WHEN ReturnQuantity > 0 THEN 'Com devolucao' ELSE 'Sem devolucao' END;




-- [27] Desconto, devolução e margem por categoria
-- Faz: soma vendas, descontos, devoluções e custo por categoria e calcula as taxas e a margem (venda - devolução - custo).
-- Obs.: TaxaDesconto = descontos / (vendas + descontos); TaxaDevolucao = devoluções / vendas;
--       Margem = (vendas - devoluções - custo) / vendas, com TotalCost como registrado.
-- Resultado: 8 categorias, vendas somam 12,41 bi e fecham com o [24] (sem "Sem categoria"). Desconto 1,24% a 1,89%;
--            devolução 0,98% a 1,48%; margem de 52,8% (Games and Toys) a 59,6% (Music, Movies and Audio Books).
--            Home Appliances: 31,6% das vendas, margem 54,1%, maiores taxas de desconto e devolução.
-- Conclusão: desconto e devolução são pequenos e variam pouco entre categorias (amplitude de 0,65 p.p. no desconto e
--            0,5 p.p. na devolução), bem menos que a margem (cerca de 7 p.p.). Games and Toys tem as menores taxas e a
--            menor margem, então a diferença de margem vem do custo em relação à venda.
--            A maior categoria tem margem ~1,4 p.p. abaixo da margem total (55,52%, [28]).
SELECT
    ISNULL(cat.ProductCategoryName, 'Sem categoria') AS Categoria,
    t.Vendas,
    t.Vendas * 100.0 / SUM(t.Vendas) OVER () AS PesoPct,
    t.Descontos  * 100.0 / NULLIF(t.Vendas + t.Descontos, 0) AS TaxaDescontoPct,
    t.Devolucoes * 100.0 / NULLIF(t.Vendas, 0) AS TaxaDevolucaoPct,
    (t.Vendas - t.Devolucoes - t.Custo) * 100.0 / NULLIF(t.Vendas, 0) AS MargemPct
FROM (
    SELECT
        sc.ProductCategoryKey,
        SUM(f.SalesAmount) AS Vendas,
        SUM(f.DiscountAmount) AS Descontos,
        SUM(f.ReturnAmount) AS Devolucoes,
        SUM(f.TotalCost) AS Custo
    FROM FactSales AS f
    LEFT JOIN DimProduct AS p ON p.ProductKey = f.ProductKey
    LEFT JOIN DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
    GROUP BY sc.ProductCategoryKey
) AS t
LEFT JOIN DimProductCategory AS cat ON cat.ProductCategoryKey = t.ProductCategoryKey
ORDER BY MargemPct;




-- [28] Margem por cenário na tabela de metas
-- Faz: soma SalesAmountQuota e GrossMarginQuota em cada cenário e calcula a margem %.
-- Resultado: Actual 12,41 bi de vendas e 6,89 bi de margem (55,52%); Budget 10,67 bi e 5,79 bi (54,26%);
--            Forecast 12,92 bi e 7,33 bi (56,75%).
-- Conclusão: a margem do Actual é a conta definida no topo do Ato: 12.413.657.608,89 - 156.839.375,87 - 5.364.896.601,78
--            (vendas, devoluções e custo do [24]) = 6.891.921.631,24, igual à margem do Actual aqui. Ou seja, a
--            "margem bruta" da tabela de metas já desconta a devolução.
--            A margem do plano não é fixa (54,26% no Budget contra 55,52% no Actual), então comparar é possível; como o
--            Budget calcula a margem não é conhecido.
--            O Actual ficou +19,1% sobre o Budget em margem contra +16,4% em vendas: o excesso de vendas (1,75 bi)
--            veio com ~63% de margem ((6,89 - 5,79) / (12,41 - 10,67)), média de 75% antes e 55% depois de jul/2008 ([30]).
--            % sobre SalesAmountQuota.
SELECT
    ScenarioKey,
    SUM(SalesAmountQuota) AS Vendas,
    SUM(GrossMarginQuota) AS Margem,
    SUM(GrossMarginQuota) * 100.0 / NULLIF(SUM(SalesAmountQuota), 0) AS MargemPct
FROM FactSalesQuota
GROUP BY ScenarioKey
ORDER BY ScenarioKey;




-- [29] Margem do Actual vs. Budget por categoria
-- Faz: por categoria, calcula a margem % do Actual e do Budget, a diferença em p.p. e o peso de cada categoria na
--      diferença total de margem. A margem do Actual por categoria também confere com a do [27].
-- Resultado: as 8 categorias têm margem do Actual acima da do Budget, de +0,77 p.p. (Audio) a +1,54 p.p. (Music, Movies
--            and Audio Books). Home Appliances, Computers e Cameras and camcorders somam 78,4% da diferença de margem em
--            dinheiro (30,8%, 26,0% e 21,6%). A soma das diferenças (1.103.440.567,91) é a do [28]. A margem do Actual
--            por categoria é idêntica à do [27] (FactSales).
-- Conclusão: o ganho de margem sobre o plano não se concentra em uma categoria: todas melhoram, e a ordem de margem é a
--            mesma no Actual e no Budget. O peso de cada categoria na diferença acompanha o peso nas vendas (as três
--            maiores somam 78,1% das vendas do Actual, Ato 2), então reflete sobretudo volume. Com os valores do [28]:
--            ~86% da diferença (947,5 mi) é o excesso de vendas à margem do Budget, (12,41 - 10,67 bi) x 54,26%, e ~14%
--            (155,9 mi) é a margem maior, 12,41 bi x (55,52% - 54,26%).
SELECT
    ISNULL(cat.ProductCategoryName, 'Sem categoria') AS Categoria,
    t.MargemActual * 100.0 / NULLIF(t.VendasActual, 0) AS MargemActualPct,
    t.MargemBudget * 100.0 / NULLIF(t.VendasBudget, 0) AS MargemBudgetPct,
    t.MargemActual * 100.0 / NULLIF(t.VendasActual, 0)
        - t.MargemBudget * 100.0 / NULLIF(t.VendasBudget, 0) AS DiferencaPP,
    t.MargemActual - t.MargemBudget AS DiferencaMargem,
    (t.MargemActual - t.MargemBudget) * 100.0 / SUM(t.MargemActual - t.MargemBudget) OVER () AS PesoNaDiferencaPct
FROM (
    SELECT
        sc.ProductCategoryKey,
        SUM(CASE WHEN q.ScenarioKey = 1 THEN q.SalesAmountQuota END) AS VendasActual,
        SUM(CASE WHEN q.ScenarioKey = 2 THEN q.SalesAmountQuota END) AS VendasBudget,
        SUM(CASE WHEN q.ScenarioKey = 1 THEN q.GrossMarginQuota END) AS MargemActual,
        SUM(CASE WHEN q.ScenarioKey = 2 THEN q.GrossMarginQuota END) AS MargemBudget
    FROM FactSalesQuota AS q
    LEFT JOIN DimProduct AS p ON p.ProductKey = q.ProductKey
    LEFT JOIN DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
    GROUP BY sc.ProductCategoryKey
) AS t
LEFT JOIN DimProductCategory AS cat ON cat.ProductCategoryKey = t.ProductCategoryKey
ORDER BY DiferencaPP;




-- [30] O excesso sobre o plano mudou depois de jul/2008?
-- Faz: divide a tabela de metas em antes e a partir de jul/2008 (o degrau do Ato 2) e compara, em cada período, vendas
--      e margem do Actual com as do Budget, incluindo a margem do excesso (diferença de margem / diferença de vendas).
-- Resultado: antes de jul/2008, o Actual ficou +12,2% sobre o Budget em vendas, com margem de 55,57% contra 53,20%
--            (excesso de 0,70 bi com margem de 75,1%). A partir de jul/2008, +21,3% em vendas, com margem de 55,46% contra
--            55,51% (excesso de 1,05 bi com margem de 55,2%). Os dois períodos somam os totais do [28].
-- Conclusão: a margem do Actual é estável nos dois períodos (55,6% e 55,5%); o que muda é a do Budget, que sobe de 53,2%
--            para 55,5%. Por isso a vantagem de margem sobre o plano (+2,37 p.p.) existe só antes de jul/2008; depois, a
--            margem fica no nível do plano (-0,05 p.p.) e o excesso de vendas vira margem à taxa do plano. Os ~63% do [28]
--            são uma média: 75% antes e 55% depois do degrau. Por que a margem do Budget sobe em jul/2008 não foi investigado.
SELECT
    t.Periodo,
    t.VendasActual,
    t.VendasBudget,
    t.VendasActual * 100.0 / NULLIF(t.VendasBudget, 0) - 100.0 AS VendasVsBudgetPct,
    t.MargemActual * 100.0 / NULLIF(t.VendasActual, 0) AS MargemActualPct,
    t.MargemBudget * 100.0 / NULLIF(t.VendasBudget, 0) AS MargemBudgetPct,
    (t.MargemActual - t.MargemBudget) * 100.0 / NULLIF(t.VendasActual - t.VendasBudget, 0) AS MargemDoExcessoPct
FROM (
    SELECT
        CASE WHEN q.DateKey < '20080701' THEN 'Antes de jul/2008' ELSE 'A partir de jul/2008' END AS Periodo,
        MIN(q.DateKey) AS Inicio,
        SUM(CASE WHEN q.ScenarioKey = 1 THEN q.SalesAmountQuota END) AS VendasActual,
        SUM(CASE WHEN q.ScenarioKey = 2 THEN q.SalesAmountQuota END) AS VendasBudget,
        SUM(CASE WHEN q.ScenarioKey = 1 THEN q.GrossMarginQuota END) AS MargemActual,
        SUM(CASE WHEN q.ScenarioKey = 2 THEN q.GrossMarginQuota END) AS MargemBudget
    FROM FactSalesQuota AS q
    GROUP BY CASE WHEN q.DateKey < '20080701' THEN 'Antes de jul/2008' ELSE 'A partir de jul/2008' END
) AS t
ORDER BY t.Inicio;








-- ==============================================================================================
-- Apêndice: verificação que não muda nenhuma conclusão do Ato 3
-- ==============================================================================================

-- [A1] A regra do custo muda com o ano ou o canal? (apoia o [26])
-- Faz: para as linhas com devolução, conta quantas seguem cada regra de custo (bruta, líquida, ambas ou nenhuma),
--      por ano e por canal.
-- Resultado: por canal, o custo líquido varia de 62,8% a 67,7% (média 65,3%); por ano, 50,4% em 2007, 93,7% em 2008
--            e 56,2% em 2009. Nenhuma linha segue as duas regras ao mesmo tempo (Ambos = 0).
-- Conclusão: o canal não explica a regra. O ano explica em parte (2008 é quase todo líquido), mas 2007 e 2009
--            misturam as duas regras. A causa não foi encontrada; como o efeito é de ~0,5 p.p. na margem,
--            o custo segue como registrado ([26]).
SELECT
    d.Dimensao, d.Valor,
    SUM(CASE WHEN x.RegraDoCusto = 'Ambos'   THEN 1 ELSE 0 END) AS Ambos,
    SUM(CASE WHEN x.RegraDoCusto = 'Bruto'   THEN 1 ELSE 0 END) AS Bruto,
    SUM(CASE WHEN x.RegraDoCusto = 'Liquido' THEN 1 ELSE 0 END) AS Liquido,
    SUM(CASE WHEN x.RegraDoCusto = 'Nenhum'  THEN 1 ELSE 0 END) AS Nenhum
FROM (
    SELECT
        CASE WHEN f.TotalCost = f.UnitCost * f.SalesQuantity
                  AND f.TotalCost = f.UnitCost * (f.SalesQuantity - f.ReturnQuantity) THEN 'Ambos'
             WHEN f.TotalCost = f.UnitCost * (f.SalesQuantity - f.ReturnQuantity)      THEN 'Liquido'
             WHEN f.TotalCost = f.UnitCost * f.SalesQuantity                           THEN 'Bruto'
             ELSE 'Nenhum' END AS RegraDoCusto,
        CAST(YEAR(f.DateKey) AS VARCHAR(20)) AS Ano,
        c.ChannelName                        AS Canal
    FROM FactSales AS f
    LEFT JOIN DimChannel AS c ON c.ChannelKey = f.channelKey
    WHERE f.ReturnQuantity > 0
) AS x
CROSS APPLY (VALUES ('Ano', x.Ano), ('Canal', x.Canal)) AS d(Dimensao, Valor)
GROUP BY d.Dimensao, d.Valor
ORDER BY d.Dimensao, d.Valor;