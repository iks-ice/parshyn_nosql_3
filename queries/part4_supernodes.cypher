// 4.1. Identify nodes with the highest degree

MATCH (n)

WITH n,
     COUNT { (n)--() } AS degree

RETURN labels(n)[0] AS nodeType,
       CASE
           WHEN n:User
               THEN 'User ' + toString(n.userId)
           WHEN n:Movie
               THEN n.title
           WHEN n:Genre
               THEN n.name
       END AS nodeName,
       degree

ORDER BY degree DESC, nodeType, nodeName
LIMIT 20;

// 4.2. Degree distribution statistics by node type

MATCH (n)

WITH labels(n)[0] AS nodeType,
     COUNT { (n)--() } AS degree

RETURN nodeType,
       count(*) AS nodesCount,
       min(degree) AS minDegree,
       max(degree) AS maxDegree,
       round(avg(degree), 2) AS avgDegree,
       percentileDisc(degree, 0.5) AS medianDegree,
       percentileDisc(degree, 0.95) AS p95Degree,
       percentileDisc(degree, 0.99) AS p99Degree,
       round(stDevP(degree), 2) AS stdDegree

ORDER BY nodeType;

// 4.3. Genre node degree analysis

MATCH (g:Genre)

WITH g,
     COUNT {
         (g)<-[:HAS_GENRE]-(:Movie)
     } AS moviesCount

RETURN g.name AS genre,
       moviesCount

ORDER BY moviesCount DESC, genre ASC;

// 4.4. Genre relationship concentration

MATCH ()-[h:HAS_GENRE]->()
WITH count(h) AS totalRelationships

MATCH (g:Genre)

WITH g,
     totalRelationships,
     COUNT {
         (g)<-[:HAS_GENRE]-(:Movie)
     } AS moviesCount

RETURN g.name AS genre,
       moviesCount,
       round(
           moviesCount * 100.0 / totalRelationships,
           2
       ) AS percentage

ORDER BY moviesCount DESC, genre ASC;

// 4.5. Profile high-degree genre traversal

PROFILE
MATCH (g:Genre {name: 'Drama'})
      <-[:HAS_GENRE]-(m:Movie)

RETURN m.movieId AS movieId,
       m.title AS title,
       m.year AS year;

// 4.6. Profile low-degree genre traversal

PROFILE
MATCH (g:Genre {name: 'Western'})
      <-[:HAS_GENRE]-(m:Movie)

RETURN m.movieId AS movieId,
       m.title AS title,
       m.year AS year;