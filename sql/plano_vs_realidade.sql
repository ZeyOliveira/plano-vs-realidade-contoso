-- Projeto: Plano vs. Realidade | ContosoRetailDW (SQL Server)
-- Pergunta central: onde o plano da empresa falha?
-- Legenda: nos resultados, a vírgula é decimal (pt-BR). Cenários: 1 = Actual, 2 = Budget, 3 = Forecast.


-- ============================================================
-- PARTE 1 - FactSalesQuota (metas): estrutura e grão
-- ============================================================

-- [1] Estrutura da tabela
-- Faz: mostra 10 linhas para conhecer as colunas.
-- Resultado: cada linha é a meta de um canal + loja + produto + mês + cenário, com 3 medidas principais
--            (SalesQuantityQuota, SalesAmountQuota, GrossMarginQuota). Amostra, não prova.
SELECT TOP(10) * FROM FactSalesQuota -- TOP 10 pra colunas disponíveis

-- [2] Total de linhas
-- Faz: conta as linhas da tabela.
-- Esperado: 7.465.911 (3 cenários x 2.488.637, ver [5])
SELECT COUNT(*) AS total_linhas FROM FactSalesQuota -- Total de linha nessa tabela

-- [3] Teste A - o grão é único?
-- Hipótese: (ChannelKey, StoreKey, ProductKey, DateKey, ScenarioKey) nunca se repete.
-- Faz: agrupa pelas 5 colunas e lista os grupos com mais de 1 linha.
-- Resultado: 0 linhas -> hipótese confirmada, nenhuma meta duplicada.
-- Obs.: SalesQuotaKey não serve para esse teste, é um contador único por construção, ou seja, um identificador dessa tabela.
SELECT ChannelKey, StoreKey, ProductKey, DateKey, ScenarioKey  -- Teste de Unicidade
FROM FactSalesQuota
GROUP BY ChannelKey, StoreKey, ProductKey, DateKey, ScenarioKey
HAVING COUNT(*) > 1

-- [4] Teste B - a ChannelKey é necessária no grão?
-- Faz: repete o Teste A sem a ChannelKey. As demais também foram testadas, e quando retiradas varios valores apareciam, sugerindo que de fato são importantes para Unicidade, enquanto a coluna ChannelKey foi redundante.
-- Resultado: 0 linhas -> loja + produto + mês + cenário já são únicos; o canal é redundante
--            para a unicidade (provável: o canal acompanha a loja; não testado).
-- Impacto: baixo, não muda soma nem comparação.
SELECT StoreKey, ProductKey, DateKey, ScenarioKey -- Teste de relevância da coluna ChannelKey no grão (removida)
FROM FactSalesQuota
GROUP BY StoreKey, ProductKey, DateKey, ScenarioKey
HAVING COUNT(*) > 1

-- [5] Teste B2 - linhas por cenário (esse teste serviu como pista)
-- Faz: conta as linhas de cada ScenarioKey.
-- Resultado: 2.488.637 em cada um dos 3 cenários.
SELECT
	ScenarioKey,  --- Linha por Cenário
	COUNT(*) AS n
FROM FactSalesQuota
GROUP BY ScenarioKey

-- [6] Teste B3 - toda combinação tem os 3 cenários?
-- Faz: conta quantas linhas cada combinação (canal + loja + produto + mês) tem, e agrupa por esse tamanho (n).
-- Resultado: n = 3 em 2.488.637 grupos.
-- Conclusão: cada combinação tem Actual, Budget e Forecast, sem faltar nenhum (o Teste A garante que
--            nenhum se repete). O cenário faz parte do grão: toda soma de metas precisa filtrar
--            um cenário, senão o total triplica.
SELECT   -- é possivel comparar os cenarios entre si com segurança?
    n,
    COUNT(*) AS QtdPorGrupos
FROM (
    SELECT ChannelKey, StoreKey, ProductKey, DateKey,
           COUNT(*) AS n
    FROM FactSalesQuota
    GROUP BY ChannelKey, StoreKey, ProductKey, DateKey
) AS grupos
GROUP BY n


-- ============================================================
-- PARTE 2 - Comparando os cenários e o realizado
-- ============================================================
-- Por quê: para responder "onde o plano falha?" é preciso comparar o PLANO com o REALIZADO.
-- A tabela de metas traz 3 versões do plano (Actual, Budget, Forecast), mas ainda não
-- sabemos se os valores diferem entre elas, nem qual delas é o plano.
-- Esta parte responde duas perguntas:
--   1) As versões diferem entre si? (uma combinação específica e os totais por cenário)
--   2) Qual versão é o realizado e qual é o plano? (total por cenário vs. total de FactSales)
-- Decisão que depende disso: qual cenário será "o plano" na análise Actual vs. Budget.

-- [7] Uma combinação nos 3 cenários
-- Faz: mostra as 3 linhas de canal 1, loja 169, produto 2077, fev/2007.
-- Resultado: Actual 8 un / 769,923 | Budget 7 un / 670,8826 | Forecast 8 un / 831,2105
--            -> as versões têm valores diferentes (um exemplo só, não generaliza).
-- Obs.: DateKey é datetime; usar o formato 'AAAAMMDD'. Com '2007-02-01' o servidor leu 2 de janeiro
--       e retornou 0 linhas.
SELECT *
FROM FactSalesQuota
WHERE ChannelKey = 1 AND StoreKey = 169 AND ProductKey = 2077 AND DateKey = '20070201'
ORDER BY ScenarioKey


-- [8] Total de metas por cenário
-- Faz: soma SalesAmountQuota em cada ScenarioKey.
-- Resultado: Forecast 12.917.294.708,1949 | Actual 12.413.657.608,8876 | Budget 10.667.465.363,6708
--            (Budget < Actual < Forecast).
SELECT
	ScenarioKey,
	SUM(SalesAmountQuota) AS 'qd.por_cenario'
FROM FactSalesQuota
GROUP BY ScenarioKey

-- [9] Total vendido (FactSales)
-- Faz: soma SalesAmount na tabela de vendas inteira.
-- Resultado: 12.413.657.608,8876, igual ao total do Actual em [8].
-- Conclusão: o Actual da tabela de metas é o realizado, então o plano a comparar é o Budget.
--            (Só os totais foram comparados; falta a checagem por combinação.)
-- Obs.: SalesAmount = UnitPrice x SalesQuantity - DiscountAmount (conferido em 3 linhas da amostra).
SELECT
	SUM(SalesAmount) AS 'total_amount'
FROM FactSales



-- [10] Combinação 169 / 2077 / fev-2007 em FactSales
-- Faz: soma SalesAmount dessa combinação em fevereiro de 2007 (data diária, por isso o intervalo).
-- Resultado: 769,923, igual ao Actual da meta para a mesma combinação.
-- Conclusão: o Actual é o realizado também por linha, além do total. Foi uma combinação só, mas, somada ao total idêntico até a quarta casa decimal, a evidência é forte. Não precisamos conferir as 2,4 milhões de combinações.
SELECT
	SUM(SalesAmount) AS total_fev2007
FROM FactSales
WHERE channelKey = 1 AND StoreKey = 169 AND ProductKey = 2077 AND DateKey >= '20070201' AND DateKey < '20070301'


-- [11] SalesAmount é líquido de desconto?
-- Faz: conta as linhas de FactSales em que SalesAmount difere de UnitPrice x SalesQuantity - DiscountAmount.
-- Resultado: 0 linhas divergentes (comparação exata).
-- Conclusão: SalesAmount = preço x quantidade - desconto em toda a tabela, ou seja, já é líquido de
--            desconto. No Ato 3, não subtrair o desconto de novo. ReturnAmount é coluna separada e
--            ainda não foi verificada.
SELECT
	COUNT(*)
FROM FactSales
WHERE SalesAmount <> (UnitPrice * SalesQuantity - DiscountAmount)


-- [12] DateKey é sempre o dia 1 do mês?
-- Faz: conta as linhas de FactSalesQuota em que o dia de DateKey não é 1.
-- Resultado: 0.
-- Conclusão: a meta é mensal em toda a tabela; agrupar por DateKey equivale a agrupar por mês.
SELECT
	COUNT(*)
FROM FactSalesQuota
WHERE DAY(DateKey) <> 1




-- [13] Há NULL nas chaves de FactSalesQuota?
-- Na análise Actual vs. Budget, NULLs distorceria os desvios por loja, categoria e canal. Esta checagem diz se esse risco existe.
-- Faz: conta as linhas em que qualquer uma das 5 colunas da chave é NULL.
-- Resultado: 0.
-- Conclusão: as chaves estão completas; JOIN e GROUP BY não perdem linhas nem criam grupos sem loja ou produto.
SELECT
    COUNT(*)
FROM FactSalesQuota
WHERE ChannelKey IS NULL
   OR StoreKey IS NULL
   OR ProductKey IS NULL
   OR DateKey IS NULL
   OR ScenarioKey IS NULL;



-- [14] Actual vs. Budget - total geral
-- Faz: soma SalesAmountQuota do Actual (realizado) e do Budget (plano) e calcula a diferença e o desvio %.
-- Resultado: Actual 12.413.657.608,89 | Budget 10.667.465.363,67 | diferença 1.746.192.245,22 | desvio +16,4%.
-- Conclusão: no total, o realizado superou o plano em 16,4%. O total pode esconder compensações;
--            próximo passo: ver onde o realizado ficou abaixo do plano (canal, categoria, loja).
SELECT
    Actual,
    Budget,
    Actual - Budget AS Diferenca,
    (Actual - Budget) * 100.0 / Budget AS DesvioPct
FROM (
    SELECT
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
) AS totais



-- [15] Actual vs. Budget por canal
-- Faz: repete [14] agrupando por canal, junta com DimChannel para o nome e ordena do menor desvio ao maior.
-- Resultado: Reseller +15,7% | Online +16,1% | Store +16,4% | Catalog +17,8% (Store pesa 56% do realizado).
-- Conclusão: nenhum canal ficou abaixo do plano e o desvio é quase uniforme (15,7% a 17,8%).
--            Hipótese: o Budget está sistematicamente baixo, não errado num canal só. A testar em loja e categoria.
SELECT * FROM DimChannel -- Checagem de Colunas

SELECT
    c.ChannelName AS Canal,
    t.Actual,
    t.Budget,
    t.Actual - t.Budget AS Diferenca,
    (t.Actual - t.Budget) * 100.0 / t.Budget AS DesvioPct,
    t.Actual * 100.0 / SUM(t.Actual) OVER () AS PesoPct,
	(t.Actual - t.Budget) * 100.0 / SUM(t.Actual - t.Budget) OVER () AS PesoDiferencaPct
FROM (
    SELECT
        ChannelKey,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY ChannelKey
) AS t
JOIN DimChannel AS c ON c.ChannelKey = t.ChannelKey
ORDER BY (t.Actual - t.Budget) * 100.0 / t.Budget



-- [16] Distribuição do desvio por loja
-- Faz: usa a CTE por loja e resume: total de lojas, quantas ficaram abaixo do plano, pior e melhor desvio.
-- Resultado: 306 lojas | 0 abaixo do plano | pior desvio +7,9% | melhor +21,8%.
-- Conclusão: nenhuma loja ficou abaixo do plano; todas superaram o Budget em 7,9% a 21,8%.
--            O plano não falhou por falta de resultado: subestimou o realizado em todas as lojas, com intensidades diferentes.

WITH lojas AS (
    SELECT
        StoreKey,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY StoreKey
)
SELECT TOP 10
    s.StoreName AS Loja,
    l.Actual,
    l.Budget,
    l.Actual - l.Budget AS Diferenca,
    (l.Actual - l.Budget) * 100.0 / NULLIF(l.Budget, 0) AS DesvioPct
FROM lojas AS l
JOIN DimStore AS s ON s.StoreKey = l.StoreKey
ORDER BY (l.Actual - l.Budget) * 100.0 / NULLIF(l.Budget, 0);



WITH lojas AS (
    SELECT
        StoreKey,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY StoreKey
)
SELECT
    COUNT(*) AS TotalLojas,
    SUM(CASE WHEN Actual < Budget THEN 1 ELSE 0 END) AS LojasAbaixoDoPlano,
    MIN((Actual - Budget) * 100.0 / NULLIF(Budget, 0)) AS PiorDesvio,
    MAX((Actual - Budget) * 100.0 / NULLIF(Budget, 0)) AS MelhorDesvio
FROM lojas



-- [17] Actual vs. Budget por categoria de produto
-- Faz: agrupa Actual e Budget por categoria (produto -> subcategoria -> categoria), com desvio %, peso no realizado e peso na diferença.
-- Resultado: 8 categorias, todas acima do plano, de +15,7% (Music, Movies and Audio Books) a +18,3% (Audio).
--            Home Appliances, Computers e Cameras and camcorders somam ~78% do realizado e da diferença em valor.
-- Conclusão: o desvio é quase uniforme entre categorias (como nos canais); a maior variação está nas lojas.
--            Em valor, o erro do plano se concentra onde está a venda.
SELECT
    ISNULL(cat.ProductCategoryName, 'Sem categoria') AS Categoria,
    t.Actual,
    t.Budget,
    t.Actual - t.Budget AS Diferenca,
    (t.Actual - t.Budget) * 100.0 / NULLIF(t.Budget, 0) AS DesvioPct,
    t.Actual * 100.0 / SUM(t.Actual) OVER () AS PesoPct,
	(t.Actual - t.Budget) * 100.0 / SUM(t.Actual - t.Budget) OVER () AS PesoDiferencaPct
FROM (
    SELECT
        sc.ProductCategoryKey,
        SUM(CASE WHEN q.ScenarioKey = 1 THEN q.SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN q.ScenarioKey = 2 THEN q.SalesAmountQuota END) AS Budget
    FROM FactSalesQuota AS q
    LEFT JOIN DimProduct AS p ON p.ProductKey = q.ProductKey
    LEFT JOIN DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
    GROUP BY sc.ProductCategoryKey
) AS t
LEFT JOIN DimProductCategory AS cat ON cat.ProductCategoryKey = t.ProductCategoryKey
ORDER BY (t.Actual - t.Budget) * 100.0 / NULLIF(t.Budget, 0)


-- Objetivo: responder se os +16,4% foram constantes ou se vieram de um único ano. A decisão que isso muda é a recomendação final. Se o desvio for estável, a recomendação é recalibrar o Budget. Se variar, o problema é de um período específico
-- [18] Actual vs. Budget por ano
-- Faz: mesmo padrão do [14], agrupado por YEAR(DateKey), para ver se o desvio persiste no tempo.
-- Resultado: 2007 +12,1% | 2008 +17,0% | 2009 +21,3%. Soma dos anos fecha com o total do [14].
-- Leitura inicial: o desvio parece crescer a cada ano. Revisada no [20]: os 17,0% de 2008 misturam dois patamares (~12% até jun, ~21% de jul em diante).
SELECT
    t.Ano,
    t.Actual,
    t.Budget,
    t.Actual - t.Budget AS Diferenca,
    (t.Actual - t.Budget) * 100.0 / NULLIF(t.Budget, 0) AS DesvioPct
FROM (
    SELECT
        YEAR(DateKey) AS Ano,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY YEAR(DateKey)
) AS t
ORDER BY t.Ano;

-- [19] Variação anual de Actual e Budget
-- Faz: usa LAG para comparar cada ano com o anterior, em Actual e em Budget; Meses confirma que os 3 anos têm 12 meses.
-- Resultado: Actual cai -9,9% (2008) e -9,0% (2009); Budget cai -13,6% e -12,2%. Meses = 12 nos três anos.
-- Leitura inicial: o plano previu queda maior que a real (dado mantido), o que explicaria o desvio crescente do [18]. Revisada no [20]: a diferença vem do degrau de jul/2008, não de uma premissa anual.

SELECT
    t.Ano,
    t.Meses,
    t.Actual,
    (t.Actual - LAG(t.Actual) OVER (ORDER BY t.Ano)) * 100.0
        / LAG(t.Actual) OVER (ORDER BY t.Ano) AS VarActualPct,
    t.Budget,
    (t.Budget - LAG(t.Budget) OVER (ORDER BY t.Ano)) * 100.0
        / LAG(t.Budget) OVER (ORDER BY t.Ano) AS VarBudgetPct
FROM (
    SELECT
        YEAR(DateKey) AS Ano,
        COUNT(DISTINCT DateKey) AS Meses,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY YEAR(DateKey)
) AS t
ORDER BY t.Ano;

--- -- [20] Actual vs. Budget por mês
-- Faz: mesmo padrão do [18], agrupado por ano e mês, para ver quando e como o desvio muda.
-- Resultado: desvio de 11,05% a 12,96% de jan/2007 a jun/2008; salta de 12,29% (jun/2008) para 21,47% (jul/2008)
--            e fica entre 21,15% e 21,47% depois, sem picos isolados.
-- Conclusão: degrau único em jul/2008 (de ~12% para ~21%), não crescimento gradual nem mês excepcional;
--            sazonalidade residual pequena (~1 p.p., fev-mar mais baixos em 2007 e 2008).

SELECT
    t.Ano,
    t.Mes,
    t.Actual,
    t.Budget,
    t.Actual - t.Budget AS Diferenca,
    (t.Actual - t.Budget) * 100.0 / NULLIF(t.Budget, 0) AS DesvioPct
FROM (
    SELECT
        YEAR(DateKey)  AS Ano,
        MONTH(DateKey) AS Mes,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY YEAR(DateKey), MONTH(DateKey)
) AS t
ORDER BY t.Ano, t.Mes;

-- [21] Actual vs. Budget antes e depois de jul/2008
-- Faz: divide o período em dois blocos de 18 meses (corte em jul/2008, visto no [20]) e compara Actual, Budget e diferença em valor.
-- Resultado: antes, desvio de 12,2% e diferença de 701 mi (40,1% do total); a partir de jul/2008, 21,3% e 1,05 bi (59,9%).
--            O Actual do 2º bloco é menor (5,95 bi contra 6,47 bi), mas o Budget caiu mais (4,90 bi contra 5,76 bi).
-- Conclusão: com o mesmo número de meses, quase 60% da diferença total (1,05 de 1,75 bi) está depois da mudança de patamar.
--            Os dois desvios já saem diferentes pelo corte; a informação nova é o peso em dinheiro.

WITH periodos AS (
    SELECT
        CASE WHEN DateKey < '20080701' THEN 1 ELSE 2 END AS Periodo,
        COUNT(DISTINCT DateKey) AS Meses,
        SUM(CASE WHEN ScenarioKey = 1 THEN SalesAmountQuota END) AS Actual,
        SUM(CASE WHEN ScenarioKey = 2 THEN SalesAmountQuota END) AS Budget
    FROM FactSalesQuota
    GROUP BY CASE WHEN DateKey < '20080701' THEN 1 ELSE 2 END
)
SELECT
    CASE p.Periodo WHEN 1 THEN 'Antes de jul/2008' ELSE 'A partir de jul/2008' END AS Periodo,
    p.Meses,
    p.Actual,
    p.Budget,
    p.Actual - p.Budget AS Diferenca,
    (p.Actual - p.Budget) * 100.0 / NULLIF(p.Budget, 0) AS DesvioPct,
    (p.Actual - p.Budget) * 100.0 / SUM(p.Actual - p.Budget) OVER () AS PesoDaDiferencaPct
FROM periodos AS p
ORDER BY p.Periodo;