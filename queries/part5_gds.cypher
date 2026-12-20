// ======================================================
// Part 5. Graph Data Science (GDS)
// MovieLens 1M Knowledge Graph
// ======================================================


// ======================================================
// 5.0. Verify GDS installation
// ======================================================

RETURN gds.version() AS gdsVersion;


SHOW PROCEDURES
YIELD name
WHERE name IN [
    'gds.pageRank.stream',
    'gds.louvain.stream',
    'gds.louvain.stats',
    'gds.shortestPath.dijkstra.stream'
]
RETURN name
ORDER BY name;


CALL gds.graph.list();


// ======================================================
// 5.1. PageRank — Movie influence analysis
// ======================================================


// Step 1. Create weighted movie-to-movie relationships.
// Weight represents the number of users who rated
// both movies at least 4 stars.

MATCH (m1:Movie)<-[r1:RATED]-(u:User)
      -[r2:RATED]->(m2:Movie)
WHERE r1.rating >= 4
  AND r2.rating >= 4
  AND m1.movieId < m2.movieId

WITH m1, m2, count(u) AS weight

WHERE COUNT { (m1)<-[:RATED]-() } > 20
  AND COUNT { (m2)<-[:RATED]-() } > 20

WITH m1, m2, weight
ORDER BY weight DESC, m1.movieId, m2.movieId
LIMIT 50000

MERGE (m1)-[co:CO_RATED]->(m2)
SET co.weight = weight

RETURN count(co) AS relationshipsCreated;


// Step 2. Verify CO_RATED relationships.

MATCH ()-[co:CO_RATED]->()
RETURN count(co) AS totalRelationships,
       min(co.weight) AS minWeight,
       max(co.weight) AS maxWeight,
       round(avg(co.weight), 2) AS avgWeight;


// Step 3. Create an undirected weighted GDS projection.

CALL gds.graph.project(
    'movieGraph',
    'Movie',
    {
        CO_RATED: {
            orientation: 'UNDIRECTED',
            properties: 'weight'
        }
    }
)
YIELD graphName, nodeCount, relationshipCount

RETURN graphName, nodeCount, relationshipCount;


// Step 4. Run weighted PageRank.
// Return the 20 most influential movies.

CALL gds.pageRank.stream(
    'movieGraph',
    {
        relationshipWeightProperty: 'weight',
        maxIterations: 20,
        dampingFactor: 0.85
    }
)
YIELD nodeId, score

WITH gds.util.asNode(nodeId) AS movie, score

RETURN movie.movieId AS movieId,
       movie.title AS title,
       movie.year AS year,
       round(score, 4) AS pageRank

ORDER BY score DESC, movieId
LIMIT 20;


// Step 5. Compare PageRank with movie popularity.

CALL gds.pageRank.stream(
    'movieGraph',
    {
        relationshipWeightProperty: 'weight',
        maxIterations: 20,
        dampingFactor: 0.85
    }
)
YIELD nodeId, score

WITH gds.util.asNode(nodeId) AS movie, score
ORDER BY score DESC, movie.movieId
LIMIT 20

MATCH (movie)<-[r:RATED]-(:User)

RETURN movie.movieId AS movieId,
       movie.title AS title,
       round(score, 4) AS pageRank,
       count(r) AS ratingsCount,
       round(avg(r.rating), 2) AS avgRating

ORDER BY pageRank DESC, movieId;


// Step 6. Visualize the strongest movie relationships.

MATCH (m1:Movie)-[co:CO_RATED]->(m2:Movie)

RETURN m1, co, m2
ORDER BY co.weight DESC
LIMIT 30;


// Step 7. Drop the movie graph projection.

CALL gds.graph.drop('movieGraph')
YIELD graphName

RETURN graphName;


// Step 8. Remove temporary movie relationships.

MATCH ()-[co:CO_RATED]->()
DELETE co;


// ======================================================
// 5.2. Louvain — User community detection
// ======================================================


// Step 1. Create weighted user-to-user relationships
// using batch processing to reduce memory consumption.


// Step 1.1. Remove existing temporary relationships.

MATCH ()-[sim:SIMILAR]->()
DELETE sim;


// Step 1.2. Create similarity relationships in batches.

CALL apoc.periodic.iterate(
    "
    MATCH (u:User)
    RETURN u.userId AS userId
    ",
    "
    MATCH (u1:User {userId: userId})
          -[r1:RATED]->(m:Movie)
          <-[r2:RATED]-(u2:User)

    WHERE r1.rating >= 4
      AND r2.rating >= 4
      AND u1.userId < u2.userId

    WITH u1, u2, count(m) AS weight

    ORDER BY weight DESC, u2.userId
    LIMIT 100

    MERGE (u1)-[sim:SIMILAR]->(u2)

    SET sim.weight = weight,
        sim.distance = 1.0 / weight
    ",
    {
        batchSize: 10,
        parallel: false,
        batchMode: 'SINGLE',
        retries: 3
    }
)
YIELD batches,
      total,
      timeTaken,
      failedOperations,
      failedBatches,
      errorMessages

RETURN batches,
       total,
       timeTaken,
       failedOperations,
       failedBatches,
       errorMessages;


// Step 1.3. Keep the 50,000 strongest relationships
// among the generated candidates.

MATCH (u1:User)-[sim:SIMILAR]->(u2:User)

WITH sim
ORDER BY sim.weight DESC, u1.userId, u2.userId
SKIP 50000

DELETE sim;


// Step 1.4. Verify generated relationships.

MATCH ()-[sim:SIMILAR]->()

RETURN count(sim) AS totalRelationships,
       min(sim.weight) AS minWeight,
       max(sim.weight) AS maxWeight,
       round(avg(sim.weight), 2) AS avgWeight;


// Step 3. Create an undirected user similarity graph.

CALL gds.graph.project(
    'userSimilarity',
    'User',
    {
        SIMILAR: {
            orientation: 'UNDIRECTED',
            properties: ['weight', 'distance']
        }
    }
)
YIELD graphName, nodeCount, relationshipCount

RETURN graphName, nodeCount, relationshipCount;


// Step 4. Run weighted Louvain.
// Store community IDs temporarily on User nodes.

CALL gds.louvain.write(
    'userSimilarity',
    {
        relationshipWeightProperty: 'weight',
        writeProperty: 'communityId',
        maxLevels: 10,
        maxIterations: 20,
        concurrency: 1
    }
)
YIELD communityCount,
      modularity,
      modularities,
      ranLevels,
      nodePropertiesWritten

RETURN communityCount,
       round(modularity, 4) AS modularity,
       modularities,
       ranLevels,
       nodePropertiesWritten;


// Step 5. Return the 10 largest communities.

MATCH (u:User)
WHERE u.communityId IS NOT NULL

WITH u.communityId AS communityId,
     count(u) AS communitySize

RETURN communityId, communitySize

ORDER BY communitySize DESC, communityId
LIMIT 10;


// Step 6. Analyze community size distribution.

MATCH (u:User)
WHERE u.communityId IS NOT NULL

WITH u.communityId AS communityId,
     count(u) AS communitySize

RETURN count(*) AS totalCommunities,
       sum(communitySize) AS totalUsers,
       min(communitySize) AS smallestCommunity,
       max(communitySize) AS largestCommunity,
       round(avg(communitySize), 2) AS avgCommunitySize,
       sum(
           CASE
               WHEN communitySize = 1 THEN 1
               ELSE 0
           END
       ) AS singletonCommunities;


// Step 7. Find the top 3 genres for each community.
// Only ratings of at least 4 stars are considered.

MATCH (u:User)-[r:RATED]->(m:Movie)
      -[:HAS_GENRE]->(g:Genre)

WHERE u.communityId IS NOT NULL
  AND r.rating >= 4

WITH u.communityId AS communityId,
     g.name AS genre,
     count(r) AS highRatingsCount

ORDER BY communityId,
         highRatingsCount DESC,
         genre ASC

WITH communityId,
     collect({
         genre: genre,
         highRatingsCount: highRatingsCount
     })[0..3] AS topGenres

MATCH (member:User {communityId: communityId})

RETURN communityId,
       count(member) AS communitySize,
       topGenres

ORDER BY communitySize DESC, communityId;


// Step 8. Analyze community genre preferences
// for the 10 largest communities.

MATCH (u:User)
WHERE u.communityId IS NOT NULL

WITH u.communityId AS communityId,
     count(u) AS communitySize

ORDER BY communitySize DESC, communityId
LIMIT 10

MATCH (member:User {communityId: communityId})
      -[r:RATED]->(m:Movie)
      -[:HAS_GENRE]->(g:Genre)

WHERE r.rating >= 4

WITH communityId,
     communitySize,
     g.name AS genre,
     count(r) AS highRatingsCount

ORDER BY communityId,
         highRatingsCount DESC,
         genre ASC

WITH communityId,
     communitySize,
     collect({
         genre: genre,
         highRatingsCount: highRatingsCount
     })[0..3] AS topGenres,
     sum(highRatingsCount) AS totalGenreRatings

UNWIND topGenres AS item

RETURN communityId,
       communitySize,
       item.genre AS genre,
       item.highRatingsCount AS highRatingsCount,
       round(
           item.highRatingsCount * 100.0 /
           totalGenreRatings,
           2
       ) AS genreSharePercent

ORDER BY communitySize DESC,
         communityId,
         highRatingsCount DESC,
         genre;


// Step 9. Visualize relationships inside
// the largest user community.

MATCH (u:User)
WHERE u.communityId IS NOT NULL

WITH u.communityId AS communityId,
     count(u) AS communitySize

ORDER BY communitySize DESC, communityId
LIMIT 1

MATCH (u1:User {communityId: communityId})
      -[sim:SIMILAR]->
      (u2:User {communityId: communityId})

RETURN u1, sim, u2

ORDER BY sim.weight DESC
LIMIT 40;


// ======================================================
// 5.3. Dijkstra — Weighted shortest paths
// ======================================================

// Reuse the userSimilarity projection from Louvain.
//
// Similarity weight represents connection strength.
// Dijkstra minimizes cost, so distance = 1 / weight.
// Stronger connections therefore have lower cost.


// Step 1. Find a suitable pair of connected users.
// Select two highly connected users.

MATCH (u:User)

WITH u,
     COUNT { (u)-[:SIMILAR]-() } AS degree

WHERE degree > 0

ORDER BY degree DESC, u.userId
LIMIT 2

RETURN u.userId AS userId,
       degree,
       u.communityId AS communityId;


// Step 2. Run Dijkstra for two highly connected users.

MATCH (u:User)

WITH u,
     COUNT { (u)-[:SIMILAR]-() } AS degree

WHERE degree > 0

ORDER BY degree DESC, u.userId
LIMIT 2

WITH collect(u) AS users
WITH users[0] AS source,
     users[1] AS target

CALL gds.shortestPath.dijkstra.stream(
    'userSimilarity',
    {
        sourceNode: source,
        targetNode: target,
        relationshipWeightProperty: 'distance'
    }
)
YIELD sourceNode,
      targetNode,
      totalCost,
      nodeIds,
      costs,
      path

RETURN gds.util.asNode(sourceNode).userId AS sourceUser,
       gds.util.asNode(targetNode).userId AS targetUser,
       round(totalCost, 6) AS totalCost,
       size(nodeIds) - 1 AS pathLength,
       size(nodeIds) - 2 AS intermediateUsers,
       [nodeId IN nodeIds |
           gds.util.asNode(nodeId).userId
       ] AS userPath,
       costs,
       path;


// Step 3. Analyze several reproducible user pairs.
// Only users connected by SIMILAR relationships
// are selected as candidates.

MATCH (u:User)

WITH u,
     COUNT { (u)-[:SIMILAR]-() } AS degree

WHERE degree > 0

WITH u
ORDER BY u.userId

WITH collect(u) AS users

UNWIND range(0, 9) AS pairIndex

WITH users[pairIndex] AS source,
     users[size(users) - 1 - pairIndex] AS target

WHERE source <> target

CALL gds.shortestPath.dijkstra.stream(
    'userSimilarity',
    {
        sourceNode: source,
        targetNode: target,
        relationshipWeightProperty: 'distance'
    }
)
YIELD sourceNode, targetNode, totalCost, nodeIds

RETURN gds.util.asNode(sourceNode).userId AS sourceUser,
       gds.util.asNode(targetNode).userId AS targetUser,
       size(nodeIds) - 1 AS pathLength,
       size(nodeIds) - 2 AS intermediateUsers,
       round(totalCost, 6) AS totalCost,
       [nodeId IN nodeIds |
           gds.util.asNode(nodeId).userId
       ] AS userPath

ORDER BY sourceUser;


// Step 4. Calculate average path length.
// Statistics are calculated for reachable pairs.

MATCH (u:User)

WITH u,
     COUNT { (u)-[:SIMILAR]-() } AS degree

WHERE degree > 0

ORDER BY u.userId

WITH collect(u) AS users

UNWIND range(0, 9) AS pairIndex

WITH users[pairIndex] AS source,
     users[size(users) - 1 - pairIndex] AS target

WHERE source <> target

CALL gds.shortestPath.dijkstra.stream(
    'userSimilarity',
    {
        sourceNode: source,
        targetNode: target,
        relationshipWeightProperty: 'distance'
    }
)
YIELD totalCost, nodeIds

WITH size(nodeIds) - 1 AS pathLength,
     totalCost

RETURN 10 AS attemptedPairs,
       count(*) AS reachablePairs,
       10 - count(*) AS unreachablePairs,
       min(pathLength) AS minPathLength,
       max(pathLength) AS maxPathLength,
       round(avg(pathLength), 2) AS avgPathLength,
       round(avg(totalCost), 6) AS avgWeightedCost,
       sum(
           CASE
               WHEN pathLength <= 6 THEN 1
               ELSE 0
           END
       ) AS pathsWithinSixHops,
       CASE
           WHEN count(*) > 0 THEN
               round(
                   100.0 * sum(
                       CASE
                           WHEN pathLength <= 6 THEN 1
                           ELSE 0
                       END
                   ) / count(*),
                   2
               )
           ELSE null
       END AS withinSixHopsPercent;


// ======================================================
// 5.4. Cleanup
// ======================================================

// Execute only after saving all results and screenshots.


// Step 1. Drop the user similarity graph projection.

CALL gds.graph.drop('userSimilarity')
YIELD graphName

RETURN graphName;


// Step 2. Remove temporary similarity relationships.

MATCH ()-[sim:SIMILAR]->()
DELETE sim;


// Step 3. Remove temporary community properties.

MATCH (u:User)
WHERE u.communityId IS NOT NULL
REMOVE u.communityId;



// Step 4. Verify that GDS projections were removed.

CALL gds.graph.list();


// Step 5. Verify that temporary relationships
// were removed.

MATCH ()-[r]->()
WHERE type(r) IN ['CO_RATED', 'SIMILAR']

RETURN count(r) AS temporaryRelationships;


// Step 6. Verify the original graph structure.

MATCH (n)
RETURN labels(n)[0] AS nodeType,
       count(n) AS total

ORDER BY nodeType;


MATCH ()-[r]->()
RETURN type(r) AS relationshipType,
       count(r) AS total

ORDER BY relationshipType;