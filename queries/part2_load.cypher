// 1. Constraints

CREATE CONSTRAINT user_id_unique IF NOT EXISTS
FOR (u:User)
REQUIRE u.userId IS UNIQUE;

CREATE CONSTRAINT movie_id_unique IF NOT EXISTS
FOR (m:Movie)
REQUIRE m.movieId IS UNIQUE;

CREATE CONSTRAINT genre_name_unique IF NOT EXISTS
FOR (g:Genre)
REQUIRE g.name IS UNIQUE;


// 2. Additional indexes

CREATE INDEX movie_title_index IF NOT EXISTS
FOR (m:Movie)
ON (m.title);

CREATE INDEX movie_year_index IF NOT EXISTS
FOR (m:Movie)
ON (m.year);


// 3. Verify constraints and indexes

SHOW CONSTRAINTS;

SHOW INDEXES;

// 4. Import users

LOAD CSV WITH HEADERS
FROM 'file:///users.csv' AS row

MERGE (u:User {
    userId: toInteger(row.userId)
})

SET u.gender = row.gender,
    u.age = toInteger(row.age),
    u.occupation = toInteger(row.occupation);


// Verify users

MATCH (u:User)
RETURN count(u) AS users;

// 5. Import movies

LOAD CSV WITH HEADERS
FROM 'file:///movies.csv' AS row

MERGE (m:Movie {
    movieId: toInteger(row.movieId)
})

SET m.title = row.title,
    m.year = toInteger(row.year);


// Verify movies

MATCH (m:Movie)
RETURN count(m) AS movies;

// 6. Import genres and HAS_GENRE relationships

LOAD CSV WITH HEADERS
FROM 'file:///movies.csv' AS row

MATCH (m:Movie {
    movieId: toInteger(row.movieId)
})

UNWIND split(row.genres, '|') AS genreName

MERGE (g:Genre {
    name: trim(genreName)
})

MERGE (m)-[:HAS_GENRE]->(g);


// Verify genres

MATCH (g:Genre)
RETURN count(g) AS genres;


// Verify HAS_GENRE relationships

MATCH (:Movie)-[r:HAS_GENRE]->(:Genre)
RETURN count(r) AS genreRelationships;


// Movies per genre

MATCH (m:Movie)-[:HAS_GENRE]->(g:Genre)
RETURN g.name AS genre,
       count(m) AS movies
ORDER BY movies DESC;


// Visualize graph

MATCH (m:Movie)-[r:HAS_GENRE]->(g:Genre)
WHERE m.movieId <= 5
RETURN m, r, g;

// 7. Import ratings in batches

CALL apoc.periodic.iterate(
    "
    LOAD CSV WITH HEADERS
    FROM 'file:///ratings.csv' AS row
    RETURN row
    ",
    "
    MATCH (u:User {
        userId: toInteger(row.userId)
    })

    MATCH (m:Movie {
        movieId: toInteger(row.movieId)
    })

    MERGE (u)-[r:RATED]->(m)

    SET r.rating = toInteger(row.rating),
        r.timestamp = toInteger(row.timestamp)
    ",
    {
        batchSize: 10000,
        parallel: false,
        retries: 3
    }
)
YIELD batches,
      total,
      timeTaken,
      committedOperations,
      failedOperations,
      failedBatches,
      errorMessages

RETURN batches,
       total,
       timeTaken,
       committedOperations,
       failedOperations,
       failedBatches,
       errorMessages;

// Verify ratings

MATCH ()-[r:RATED]->()
RETURN count(r) AS totalRatings;

// 8. Data integrity verification

MATCH (n)
RETURN labels(n) AS labels,
       count(n) AS total
ORDER BY total DESC;

MATCH ()-[r]->()
RETURN type(r) AS relationshipType,
       count(r) AS total
ORDER BY total DESC;

MATCH (u:User)-[r:RATED]->(m:Movie)

WITH u.userId AS userId,
     m.movieId AS movieId,
     count(r) AS total

WHERE total > 1

RETURN userId, movieId, total;

MATCH ()-[r:RATED]->()
RETURN min(r.rating) AS minRating,
       max(r.rating) AS maxRating,
       avg(r.rating) AS avgRating,
       count(r.rating) AS validRatings,
       count(r.timestamp) AS validTimestamps,
       count(r) AS totalRatings;

       MATCH (u:User)
OPTIONAL MATCH (u)-[r:RATED]->(:Movie)

WITH u, count(r) AS ratingsCount

RETURN min(ratingsCount) AS minRatings,
       max(ratingsCount) AS maxRatings,
       avg(ratingsCount) AS avgRatings;