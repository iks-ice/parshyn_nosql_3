// Query 1. Thriller movies with average rating above 4

MATCH (g:Genre {name: 'Thriller'})
      <-[:HAS_GENRE]-(m:Movie)
      <-[r:RATED]-(:User)

WITH m,
     avg(r.rating) AS avgRating,
     count(r) AS ratingsCount

WHERE avgRating > 4.0

RETURN m.movieId AS movieId,
       m.title AS title,
       m.year AS year,
       round(avgRating, 2) AS avgRating,
       ratingsCount

ORDER BY avgRating DESC,
         ratingsCount DESC,
         movieId ASC;

         
// Query 2. Users who rated more than 50 movies with 5 stars

MATCH (u:User)-[r:RATED]->(m:Movie)
WHERE r.rating = 5

WITH u, count(DISTINCT m) AS moviesCount

WHERE moviesCount > 50

RETURN u.userId AS userId,
       u.gender AS gender,
       u.age AS age,
       u.occupation AS occupation,
       moviesCount

ORDER BY moviesCount DESC, userId ASC;


// Query 3. Common favorite movies of two users

MATCH (u1:User {userId: 1})-[r1:RATED]->(m:Movie)
      <-[r2:RATED]-(u2:User {userId: 2})

WHERE r1.rating >= 4
  AND r2.rating >= 4

RETURN m.movieId AS movieId,
       m.title AS title,
       m.year AS year,
       r1.rating AS user1Rating,
       r2.rating AS user2Rating,
       (r1.rating + r2.rating) / 2.0 AS avgRating

ORDER BY avgRating DESC, movieId ASC;


// Query 4. Genre rating statistics

MATCH (:User)-[r:RATED]->(m:Movie)
      -[:HAS_GENRE]->(g:Genre)

WITH g,
     avg(r.rating) AS avgRating,
     count(r) AS ratingsCount,
     count(DISTINCT m) AS moviesCount

ORDER BY avgRating DESC, ratingsCount DESC

RETURN g.name AS genre,
       round(avgRating, 2) AS avgRating,
       ratingsCount,
       moviesCount;

// Query 5. User-based collaborative filtering

MATCH (u:User {userId: 1})-[r1:RATED]->(m:Movie)
      <-[r2:RATED]-(similar:User)

WHERE r1.rating >= 4
  AND r2.rating >= 4
  AND u <> similar

WITH u, similar, count(DISTINCT m) AS similarity

ORDER BY similarity DESC, similar.userId ASC
LIMIT 20

MATCH (similar)-[r3:RATED]->(rec:Movie)

WHERE r3.rating >= 4
  AND NOT EXISTS {
      MATCH (u)-[:RATED]->(rec)
  }

WITH rec,
     count(DISTINCT similar) AS recommendedBy,
     avg(r3.rating) AS avgRating,
     sum(similarity * r3.rating) * 1.0 /
         sum(similarity) AS weightedRating

ORDER BY weightedRating DESC,
         recommendedBy DESC,
         rec.movieId ASC

RETURN rec.movieId AS movieId,
       rec.title AS title,
       rec.year AS year,
       recommendedBy,
       round(avgRating, 2) AS avgRating,
       round(weightedRating, 2) AS weightedRating

LIMIT 10;

// Query 6. Shortest path between two users

MATCH (u1:User {userId: 1}),
      (u2:User {userId: 2})

MATCH p = shortestPath(
    (u1)-[:RATED*]-(u2)
)

RETURN p,
       length(p) AS pathLength;


// Query 6.1. Detailed shortest path information

MATCH (u1:User {userId: 1}),
      (u2:User {userId: 2})

MATCH p = shortestPath(
    (u1)-[:RATED*]-(u2)
)

RETURN length(p) AS pathLength,
       [n IN nodes(p) |
           CASE
               WHEN n:User
               THEN 'User ' + toString(n.userId)
               ELSE n.title
           END
       ] AS pathNodes,
       [r IN relationships(p) |
           r.rating
       ] AS ratings;