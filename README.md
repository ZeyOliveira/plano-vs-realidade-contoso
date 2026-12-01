# Plano vs. Realidade: onde o plano da empresa falha?

Análise em SQL Server sobre a base ContosoRetailDW, uma base de demonstração fictícia da Microsoft (dados sintéticos).

**Técnicas:** agregação condicional (`CASE` dentro de `SUM`), CTEs, funções de janela (`LAG`, `SUM() OVER`) e auditoria de granularidade e integridade.

Os números entre colchetes, como [14], apontam para o bloco correspondente em `sql/plano_vs_realidade.sql`.

## Resposta em 30 segundos

O plano (Budget) ficou abaixo do realizado em todos os recortes analisados: no total, o realizado superou o plano em **16,4%** [14]. O que chama atenção não é o erro médio, e sim **quando ele muda**: até jun/2008 o realizado superava o plano em ~12%; de jul/2008 em diante, em ~21%, e não voltou [20], [21]. Esse segundo período concentra **59,9% da diferença total** (1,05 de 1,75 bi) [21].

Pergunta de apoio: *posso somar a tabela de metas sem errar?* Sim, desde que se filtre um cenário por vez. Sem isso, o total mistura os três cenários (realizado, orçamento e previsão) [6], [8].

*Recomendações provisórias mais abaixo; a versão final depende do Ato 3.*

## Dados e contexto

- **Base:** ContosoRetailDW, base de demonstração **fictícia** da Microsoft (dados sintéticos). Este repositório não inclui os dados; veja [Como reproduzir](#como-reproduzir).
- **Tabela central:** `FactSalesQuota`, com metas mensais por canal, loja e produto, em 3 cenários: 1 = Actual, 2 = Budget, 3 = Forecast [1], [12].
- **Período e escala:** 36 meses (jan/2007 a dez/2009) [18], [19], 4 canais [15], 306 lojas [16] e 8 categorias de produto [17].
- **Plano = Budget; realizado = Actual.** O Actual da tabela de metas foi validado contra as vendas reais (`FactSales`) [8], [9], [10].
- **Desvio** = (Actual − Budget) ÷ Budget. Positivo significa realizado acima do plano.
- **Valores:** `bi` = bilhões e `mi` = milhões, na unidade monetária da base (a moeda não foi verificada; veja Limitações).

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

## Ato 3: onde o dinheiro vaza?

*Em andamento.* Margem depois de desconto e devolução, cruzada com estoque. Já verificado: `SalesAmount` é líquido de desconto [11]. Pendente: `ReturnAmount` (devoluções), que está em coluna separada e ainda não foi verificada [11].

## Recomendações (provisórias, só com base no Ato 2)

1. **Descobrir o que mudou na construção do Budget em jul/2008.** De um mês para o outro, o realizado passou de ~12% para ~21% acima do plano e ficou assim [20]. Se foi uma decisão, convém documentá-la; se não foi, é um erro de calibração a corrigir. O que está em jogo: 1,05 bi de diferença nos 18 meses seguintes [21].
2. **Se o Budget serve de meta de desempenho, revisar como ela é definida.** No período analisado, todas as 306 lojas ficaram acima do plano [16]; por isso o critério "abaixo do plano = problema" nunca dispara. E o desvio varia de +7,9% a +21,8% entre lojas [16]: essa diferença pode vir do desempenho de cada loja, do erro do plano ou do trecho do período em que a loja aparece nos dados, e esses efeitos não estão separados aqui.
3. *Em andamento: depende do Ato 3 (margem × estoque).*

## Limitações

- **Dados sintéticos.** Descrevo padrões, não causas: não sei por que o desvio mudou em jul/2008.
- **Sem cruzamentos.** Cada recorte (canal, categoria, loja, tempo) foi analisado separadamente; não cruzei, por exemplo, ano × canal. A mudança de patamar vale para o total.
- **Dispersão entre lojas.** O desvio por loja [16] soma os 36 meses, que incluem os dois patamares do plano. Se houver lojas presentes só em parte do período, o desvio delas reflete o patamar do plano daquele trecho, e não só o desempenho. Não cruzei loja × período.
- **Valor, não volume.** A análise usa `SalesAmountQuota`. A tabela também tem quantidade (`SalesQuantityQuota`) [1], que não analisei, então não sei se a diferença vem de volume ou de preço.
- **Moeda.** Não verifiquei se há mais de uma moeda (`CurrencyKey`) em `FactSalesQuota`; os valores foram somados como estão.
- **Forecast.** Só comparei os totais dos três cenários [8]; o Forecast não foi analisado.
- **Corte de jul/2008.** Escolhido a partir da série mensal [20]; por isso os dois desvios do [21] já saem diferentes, e o que o bloco acrescenta é o peso em valor.

## Como reproduzir

1. Baixe a base na página oficial da Microsoft: [Microsoft Contoso BI Demo Dataset for Retail Industry](https://www.microsoft.com/download/details.aspx?id=18279). Só o `ContosoBIdemoBAK.exe` é necessário; o `ContosoBIdemoABF.exe` traz o cubo OLAP, que este projeto não usa.
2. Execute o `.exe` para extrair o `ContosoRetailDW.bak`.
3. No SSMS, clique com o botão direito em *Databases*, escolha *Restore Database…* e restaure o `.bak` como `ContosoRetailDW`.
4. Abra `sql/plano_vs_realidade.sql`, selecione um bloco e execute (F5). Os blocos são consultas de leitura e independentes entre si; a numeração `[n]` é a mesma citada neste README.

Notas técnicas:

- **Datas em `'AAAAMMDD'`.** Num servidor com idioma pt-BR, `'2007-02-01'` foi lido como 2 de janeiro e retornou 0 linhas [7].
- **Resultados nos comentários** estão arredondados e usam vírgula decimal (pt-BR).

A base é um conjunto de demonstração da Microsoft e não é redistribuída aqui.

## Estrutura do repositório

```
.
├── README.md
├── sql/
│   └── plano_vs_realidade.sql      # blocos [1] a [21]
└── docs/
    └── img/
        └── grafico_desvio_mensal.png
```
