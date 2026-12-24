# Plano vs. Realidade: onde o plano da empresa falha?

Análise em SQL Server sobre a base ContosoRetailDW, uma base de demonstração fictícia da Microsoft (dados sintéticos).

**Técnicas:** agregação condicional (`CASE` dentro de `SUM`), CTEs, subconsultas derivadas, funções de janela (`LAG`, `SUM() OVER`), `NULLIF`, `CROSS APPLY` e auditoria de granularidade e integridade.

Os números entre colchetes, como [14], apontam para o bloco correspondente: [1] a [21] em `sql/plano_vs_realidade.sql` (Atos 1 e 2); [22] a [30] e [A1] em `sql/plano_vs_realidade_ato3.sql` (Ato 3).

## Resposta em 30 segundos

O plano (Budget) ficou abaixo do realizado em todos os recortes analisados: no total, o realizado superou o plano em **16,4%** [14]. O que chama atenção não é o erro médio, e sim **quando ele muda**: até jun/2008 o realizado superava o plano em ~12%; de jul/2008 em diante, em ~21%, e não voltou [20], [21]. Esse segundo período concentra **59,9% da diferença total** (1,05 de 1,75 bi) [21].

Esse excesso **virou margem**: a margem em valor do realizado ficou +19,1% acima da do plano, contra +16,4% em vendas [28]. Mas a margem do realizado é estável (55,6% antes e 55,5% depois de jul/2008); só antes do degrau ela superou a do plano. Depois, o excesso de vendas (1,05 bi) entrou a uma margem próxima à do plano [30]. Desconto (1,24% a 1,89%) e devolução (0,98% a 1,48%), por categoria, pesam pouco [27]. O estoque não foi analisado.

Pergunta de apoio: *posso somar a tabela de metas sem errar?* Sim, desde que se filtre um cenário por vez. Sem isso, o total mistura os três cenários (realizado, orçamento e previsão) [6], [8].

## Dados e contexto

- **Base:** ContosoRetailDW, base de demonstração **fictícia** da Microsoft (dados sintéticos). Este repositório não inclui os dados; veja [Como reproduzir](#como-reproduzir).
- **Tabela central:** `FactSalesQuota`, com metas mensais por canal, loja e produto, em 3 cenários: 1 = Actual, 2 = Budget, 3 = Forecast [1], [12].
- **Período e escala:** 36 meses (jan/2007 a dez/2009) [18], [19], 4 canais [15], 306 lojas [16] e 8 categorias de produto [17].
- **Plano = Budget; realizado = Actual.** O Actual da tabela de metas foi validado contra as vendas reais (`FactSales`), no total e por ano [8], [9], [10], [25].
- **Desvio** = (Actual − Budget) ÷ Budget. Positivo significa realizado acima do plano.
- **Valores:** `bi` = bilhões e `mi` = milhões, na unidade monetária da base (uma só moeda em `FactSales` [24]; em `FactSalesQuota`, não verificada; veja Limitações).
- **Margem** (Ato 3) = vendas − devoluções − custo, em % das vendas.

## Ato 1: posso confiar nos números?

Antes de comparar, auditei a tabela de metas. Cada linha abaixo diz o que testei, o que encontrei e que decisão isso muda.

| O que testei | Resultado | Decisão que muda | Bloco |
|---|---|---|---|
| A meta de cada linha é única? (grão) | Sim: canal + loja + produto + mês + cenário não se repete (0 duplicatas); o canal é redundante para a unicidade | Posso agrupar sem contar a mesma meta duas vezes | [3], [4] |
| Toda combinação tem os 3 cenários? | Sim: 2.488.637 combinações, cada uma com Actual, Budget e Forecast | Toda soma de metas precisa filtrar um cenário | [5], [6] |
| Os cenários diferem entre si? | Sim: Budget 10,67 bi < Actual 12,41 bi < Forecast 12,92 bi | Faz sentido compará-los | [7], [8] |
| Qual cenário é o realizado? | O Actual: total igual ao de `FactSales` (12,41 bi) e igual na combinação conferida (769,923) | Uso o Actual como realizado e o Budget como plano | [8], [9], [10] |
| `SalesAmount` já é líquido de desconto? | Sim: preço × quantidade − desconto em todas as linhas (0 divergências) | No Ato 3, não subtrair o desconto de novo | [11] |
| Datas e chaves estão íntegras? | A meta cai sempre no dia 1 (0 exceções) e não há NULL nas chaves | Agrupar por mês é seguro; JOIN e GROUP BY não perdem linhas | [12], [13] |

**Resposta à pergunta de apoio:** a tabela de metas pode ser somada, filtrando um cenário. Somar os três totais do [8] daria cerca de 36 bi, contra 12,4 bi do Actual.

## Ato 2: onde o plano falha?

Comparei o realizado (Actual) com o plano (Budget) em cada recorte.

1. **O realizado superou o plano em todos os recortes analisados.** No total, +16,4%: Actual 12,41 bi contra Budget 10,67 bi, diferença de 1,75 bi [14]. Nenhum canal [15], nenhuma categoria [17] e nenhuma das 306 lojas [16] ficou abaixo do plano.
2. **Canal e categoria quase não diferem; a maior dispersão está entre as lojas.** Os canais ficam entre +15,7% e +17,8% [15], as categorias entre +15,7% e +18,3% [17] e as lojas entre +7,9% e +21,8% [16]. Nenhuma loja ficou abaixo do plano, mas a diferença de uma loja para outra não é pequena, e só com esses dados não dá para saber se ela vem de desempenho ou de erro do plano.
3. **Em valor, o erro está onde está a venda.** Home Appliances, Computers e Cameras and camcorders somam ~78% do realizado e da diferença [17]; o canal Store pesa 56% do realizado [15].
4. **O erro não é gradual, é um degrau.** O desvio mensal fica entre 11,05% e 12,96% até jun/2008, salta de 12,29% (jun) para 21,47% (jul/2008) e permanece entre 21,15% e 21,47% até dez/2009 [20].
5. **O segundo período pesa mais em dinheiro.** Em dois blocos de 18 meses, o desvio passa de 12,2% (diferença de 701 mi, 40,1% do total) para 21,3% (1,05 bi, 59,9%). O Actual do segundo bloco é menor (5,95 bi contra 6,47 bi), mas o Budget caiu mais (4,90 bi contra 5,76 bi) [21].

![Desvio mensal do realizado sobre o plano, de jan/2007 a dez/2009: cerca de 12% até jun/2008, salto para cerca de 21% em jul/2008](docs/img/grafico_desvio_mensal.png)

> **O que mudei de ideia:** a leitura por ano [18] (12,1% → 17,0% → 21,3%) sugeria um erro que cresce a cada ano, e a variação anual [19] (Budget -13,6% e -12,2%; Actual -9,9% e -9,0%) sugeria uma premissa de queda maior que a real, ano a ano. O corte mensal [20] mostrou outra coisa: os 17,0% de 2008 são a média de dois patamares, ~12% até jun e ~21% de jul em diante. O que parecia crescimento anual é um único salto em jul/2008.

## Ato 3: o excesso sobre o plano virou margem?

O Ato 2 mostrou que o realizado supera o plano. Falta saber se esse excesso vale dinheiro ou se some no caminho. A margem é calculada sobre `FactSales`, o realizado.

> **O que mudei de ideia:** comecei procurando onde o dinheiro vaza (desconto, devolução e custo). Não encontrei vazamento relevante, e a pergunta passou a ser se o excesso virou margem. A resposta mudou depois de jul/2008.

Antes de calcular a margem, testei de onde vêm os números. Cada linha abaixo diz o que testei, o que encontrei e que decisão isso muda.

| O que testei | Resultado | Decisão que muda | Bloco |
|---|---|---|---|
| `FactSales` é o realizado da tabela de metas? | Sim: fecha com o Actual em 2007, 2008 e 2009 (diferença 0,00) | Calculo a margem em `FactSales` | [25] |
| Há mais de uma moeda? | Não: só `CurrencyKey` = 1 | Somo direto, sem conversão | [24] |
| O desconto entra de novo na margem? | Não: `SalesAmount` já é líquido de desconto | Não o subtraio duas vezes | [11], [27] |
| Como devolução e custo são calculados? | A devolução é preço × quantidade devolvida em todas as linhas; o custo diverge só nas linhas com devolução (480.943 de 3.406.089) | Uso `TotalCost` como registrado; a escolha de convenção move a margem em ~0,5 p.p. | [26] |
| A margem do Actual é a da tabela de metas? | Sim: vendas − devoluções − custo de `FactSales` = `GrossMarginQuota` do Actual (6,89 bi) | Comparo com o Budget na mesma conta | [28] |
| E a `FactOnlineSales`? | É um fato separado, com 12,6 mi de linhas no mesmo período; o Actual fecha sem ela | Fica fora do escopo; não falo em "vendas totais da empresa" | [23], [25] |

1. **O vazamento é pequeno.** A taxa de desconto vai de 1,24% a 1,89% e a de devolução de 0,98% a 1,48%, por categoria; a margem vai de 52,8% (Games and Toys) a 59,6% (Music, Movies and Audio Books). A diferença entre categorias vem do custo, e não do desconto ou da devolução [27].
2. **O excesso virou margem.** O realizado tem margem de 55,52% contra 54,26% do plano; em valor, +19,1% de margem contra +16,4% de vendas. O excesso de vendas (1,75 bi) veio com ~63% de margem [28].
3. **O ganho é amplo e vem de vender mais, em valor.** Todas as 8 categorias ficam acima do plano em margem (+0,77 a +1,54 p.p.). ~86% da diferença de margem é o excesso de vendas à margem do plano, e ~14% é margem maior [29].
4. **A margem extra existe só antes do degrau.** A margem do realizado é estável; é a do plano que é maior no segundo período. A partir de jul/2008, o excesso de 1,05 bi entra à margem do plano [30].

| Período | Vendas vs. plano | Margem do realizado | Margem do plano | Margem do excesso |
|---|---|---|---|---|
| Antes de jul/2008 | +12,2% | 55,57% | 53,20% | 75,1% |
| A partir de jul/2008 | +21,3% | 55,46% | 55,51% | 55,2% |

**O que o Ato 3 não responde:** o estoque ficou fora do escopo, e não investiguei por que a margem do plano é maior no segundo período.

## Recomendações

1. **Descobrir o que mudou na construção do Budget em jul/2008.** De um mês para o outro, o realizado passou de ~12% para ~21% acima do plano e ficou assim [20]; e a margem do plano é maior no período seguinte (55,5% contra 53,2%) [30]. Esses dois fatos apontam para a construção do plano, sem mostrar a causa. Se foi uma decisão, convém documentá-la; se não foi, é um erro de calibração a corrigir. O que está em jogo: 1,05 bi de diferença nos 18 meses seguintes [21].
2. **Se o Budget serve de meta de desempenho, revisar como ela é definida.** No período analisado, todas as 306 lojas ficaram acima do plano [16]; por isso o critério "abaixo do plano = problema" nunca dispara. E o desvio varia de +7,9% a +21,8% entre lojas [16]: essa diferença pode vir do desempenho de cada loja, do erro do plano ou do trecho do período em que a loja aparece nos dados, e esses efeitos não estão separados aqui.
3. **Se for revisar o Budget, no período de maior desvio o ajuste está nas vendas, e não na margem.** A partir de jul/2008 a margem do plano (55,5%) já bate com a do realizado (55,5%), e o excesso de 1,05 bi entrou a uma margem próxima (55,2%) [30]. Antes, o realizado também superou o plano em margem (55,6% contra 53,2%) [30]. *O estoque não foi analisado.*

## Limitações

- **Dados sintéticos.** Descrevo padrões, não causas: não sei por que o desvio mudou em jul/2008.
- **Sem cruzamentos.** Cada recorte (canal, categoria, loja, tempo) foi analisado separadamente; não cruzei, por exemplo, ano × canal. A mudança de patamar vale para o total.
- **Dispersão entre lojas.** O desvio por loja [16] soma os 36 meses, que incluem os dois patamares do plano. Se houver lojas presentes só em parte do período, o desvio delas reflete o patamar do plano daquele trecho, e não só o desempenho. Não cruzei loja × período.
- **Valor, não volume.** A análise usa `SalesAmountQuota`. A tabela também tem quantidade (`SalesQuantityQuota`) [1], que não analisei, então não sei se a diferença vem de volume ou de preço.
- **Moeda.** Verifiquei a moeda só em `FactSales` [24]; em `FactSalesQuota`, não.
- **Forecast.** Só comparei os totais e a margem dos três cenários [8], [28]; não o analisei mais a fundo.
- **Corte de jul/2008.** Escolhido a partir da série mensal [20]; por isso os dois desvios do [21] já saem diferentes, e o que o bloco acrescenta é o peso em valor. Na margem [30], o mesmo corte compara dois períodos de 18 meses e não mostra se a margem do plano muda de uma vez em jul/2008 ou aos poucos.
- **Escopo das vendas.** O realizado é `FactSales`. `FactOnlineSales` (12,6 mi de linhas) existe no mesmo período, o Actual fecha sem ela, e a relação entre as duas não foi investigada [23], [25]. Não afirmo nada sobre as vendas totais da empresa.
- **Margem do plano.** Não sei como o Budget calcula a margem [28]. A margem do excesso (75,1% e 55,2%) é uma diferença de totais, e não o efeito causal do excesso [30].
- **Custo e devolução.** A devolução é valorizada a preço cheio, sem desconto, e o custo diverge das fórmulas simples nas linhas com devolução, sem causa identificada; a escolha de convenção move a margem em ~0,5 p.p. [26], [A1].
- **Estoque.** Não analisado.

## Como reproduzir

1. Baixe a base na página oficial da Microsoft: [Microsoft Contoso BI Demo Dataset for Retail Industry](https://www.microsoft.com/download/details.aspx?id=18279). Só o `ContosoBIdemoBAK.exe` é necessário; o `ContosoBIdemoABF.exe` traz o cubo OLAP, que este projeto não usa.
2. Execute o `.exe` para extrair o `ContosoRetailDW.bak`.
3. No SSMS, clique com o botão direito em *Databases*, escolha *Restore Database…* e restaure o `.bak` como `ContosoRetailDW`.
4. Abra `sql/plano_vs_realidade.sql` (Atos 1 e 2) ou `sql/plano_vs_realidade_ato3.sql` (Ato 3), selecione um bloco e execute (F5). Os blocos são consultas de leitura e independentes entre si; a numeração `[n]` é a mesma citada neste README. O apêndice [A1] é uma verificação que não muda nenhuma conclusão.

Notas técnicas:

- **Datas em `'AAAAMMDD'`.** Num servidor com idioma pt-BR, `'2007-02-01'` foi lido como 2 de janeiro e retornou 0 linhas [7].
- **Resultados nos comentários** estão arredondados e usam vírgula decimal (pt-BR).

A base é um conjunto de demonstração da Microsoft e não é redistribuída aqui.

## Estrutura do repositório

```
.
├── README.md
├── sql/
│   ├── plano_vs_realidade.sql          # Atos 1 e 2: blocos [1] a [21]
│   └── plano_vs_realidade_ato3.sql     # Ato 3: blocos [22] a [30] e apêndice [A1]
└── docs/
    └── img/
        └── grafico_desvio_mensal.png
```
