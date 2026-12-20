# MovieLens Knowledge Graph — Recommendation System

## Опис проєкту

Метою проєкту є побудова рекомендаційної системи на основі графової бази даних Neo4j з використанням датасету MovieLens 1M.

Датасет містить:

- 6 040 користувачів;
- 3 883 фільми;
- 1 000 209 оцінок;
- 18 жанрів.

Джерело: https://grouplens.org/datasets/movielens/1m/

### Технології

- Python
- Neo4j 5.18 Community
- Docker Compose
- Cypher
- APOC
- Graph Data Science (GDS)

## Частина 1. Проєктування схеми графа

### Схема графа

```text
+-----------------------+
|         User          |
+-----------------------+
| userId: Integer       |
| gender: String        |
| age: Integer          |
| occupation: Integer   |
+-----------------------+
           |
           | RATED
           | rating: Integer
           | timestamp: Integer
           v
+-----------------------+
|         Movie         |
+-----------------------+
| movieId: Integer      |
| title: String         |
| year: Integer         |
+-----------------------+
           |
           | HAS_GENRE
           v
+-----------------------+
|         Genre         |
+-----------------------+
| name: String          |
+-----------------------+
```

### 1. Які сутності стали вузлами, а які — ребрами? Чому?

У графовій моделі було виділено три основні типи вузлів: User, Movie та Genre. Кожен із них представляє самостійну сутність предметної області.

Вузол User містить ідентифікатор користувача та демографічні характеристики. Вузол Movie містить ідентифікатор фільму, його назву та рік випуску. Вузол Genre представляє окремий жанр.

Для моделювання взаємодії між сутностями використовуються два типи ребер:

- RATED — зв'язок між користувачем і фільмом, який містить оцінку та час її встановлення.
- HAS_GENRE — зв'язок між фільмом та його жанром.

Така структура дозволяє природно моделювати зв'язки many-to-many та виконувати багатокрокові обходи графа, необхідні для рекомендаційної систем

## Частина 2. Завантаження даних

### 2.1. Підготовка датасету

Оригінальні файли MovieLens 1M використовують роздільник `::` та кодування Latin-1. Для підготовки даних до імпорту в Neo4j було розроблено Python-скрипт `convert.py`.

Скрипт виконує такі операції:

- конвертація DAT-файлів у CSV;
- перетворення кодування Latin-1 у UTF-8;
- виділення року випуску фільму з його назви за допомогою регулярного виразу;
- видалення поштового індексу користувача;
- перевірка допустимого діапазону оцінок;
- перевірка кількості конвертованих записів;
- обробка помилок із зазначенням файлу та номера рядка.

Для конвертації використовується стандартна бібліотека Python: `csv`, `re` та `pathlib`.

Обробка файлів виконується потоково, рядок за рядком, що дозволяє уникнути завантаження всього датасету в оперативну пам'ять.

Жанри залишаються у CSV у вигляді рядка з роздільником `|`. Створення окремих вузлів Genre та зв'язків HAS_GENRE виконується на етапі імпорту в Neo4j.

Для запуску конвертації:

```bash
python3 convert.py
```

Очікувана кількість записів:

| Файл | Кількість записів |
|---|---:|
| movies.csv | 3 883 |
| users.csv | 6 040 |
| ratings.csv | 1 000 209 |

Підготовлені CSV-файли зберігаються в директорії `import/`, яка підключена до Docker-контейнера Neo4j через bind mount.

## 3. Cypher Queries

This section demonstrates Cypher queries of different complexity, from basic filtering and aggregation to collaborative filtering and graph traversal.

All queries are available in [`queries/part3.cypher`](queries/part3.cypher).

### 3.1. Thriller movies with an average rating above 4.0

The query finds movies connected to the Thriller genre, calculates their average rating and total number of ratings, and filters movies with an average rating above 4.0.

The `WITH` clause performs aggregation by movie, while `WHERE` filters the aggregated results. The results are sorted by average rating and rating count.

![Thriller movies](screenshots/09_query1_thrillers.png)

### 3.2. Users who rated more than 50 movies with 5 stars

The query identifies users who assigned the maximum rating to more than 50 distinct movies.

The ratings are filtered before aggregation. The `count(DISTINCT m)` function calculates the number of unique movies rated with five stars by each user.

![Top raters](screenshots/10_query2_top_raters.png)

### 3.3. Common favorite movies

The query finds movies that both users with IDs 1 and 2 rated at least 4.

The graph pattern connects two users through a shared movie node:

```text
(User 1)-[:RATED]->(Movie)<-[:RATED]-(User 2)
```

This approach demonstrates how graph databases naturally represent shared interests without explicitly joining multiple copies of a ratings table.

![Common favorite movies](screenshots/11_query3_common_movies.png)

### 3.4. Genre rating statistics

The query calculates the average rating, total number of ratings, and number of distinct rated movies for each genre.

The aggregation follows the graph pattern:

```text
(User)-[:RATED]->(Movie)-[:HAS_GENRE]->(Genre)
```

The average rating is calculated across