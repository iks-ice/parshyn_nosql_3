import csv
import re
from pathlib import Path


BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data" / "ml-1m"
IMPORT_DIR = BASE_DIR / "import"

EXPECTED_COUNTS = {
    "movies": 3883,
    "users": 6040,
    "ratings": 1000209,
}


def parse_movie(parts):
    movie_id, title, genres = parts

    match = re.search(r"\((\d{4})\)$", title)

    if match:
        year = int(match.group(1))
        title = title[:match.start()].strip()
    else:
        year = None

    return [
        int(movie_id),
        title,
        year,
        genres,
    ]


def parse_user(parts):
    user_id, gender, age, occupation, _ = parts

    return [
        int(user_id),
        gender,
        int(age),
        int(occupation),
    ]


def parse_rating(parts):
    user_id, movie_id, rating, timestamp = parts

    rating = int(rating)

    if not 1 <= rating <= 5:
        raise ValueError(f"Invalid rating: {rating}")

    return [
        int(user_id),
        int(movie_id),
        rating,
        int(timestamp),
    ]


def convert_file(name, headers, parser):
    source = DATA_DIR / f"{name}.dat"
    destination = IMPORT_DIR / f"{name}.csv"

    count = 0

    with (
        source.open("r", encoding="latin-1") as f_in,
        destination.open(
            "w",
            encoding="utf-8",
            newline="",
        ) as f_out,
    ):
        writer = csv.writer(f_out)
        writer.writerow(headers)

        for line_number, line in enumerate(f_in, start=1):
            try:
                parts = line.rstrip("\r\n").split("::")
                row = parser(parts)

                writer.writerow(row)
                count += 1

            except ValueError as error:
                raise ValueError(
                    f"{source.name}, line {line_number}: {error}"
                ) from error

    expected = EXPECTED_COUNTS[name]

    if count != expected:
        raise ValueError(
            f"{name}: expected {expected}, got {count}"
        )

    print(f"{source.name} -> {destination.name}: {count:,} rows")

    return count


def main():
    IMPORT_DIR.mkdir(parents=True, exist_ok=True)

    convert_file(
        name="movies",
        headers=["movieId", "title", "year", "genres"],
        parser=parse_movie,
    )

    convert_file(
        name="users",
        headers=["userId", "gender", "age", "occupation"],
        parser=parse_user,
    )

    convert_file(
        name="ratings",
        headers=["userId", "movieId", "rating", "timestamp"],
        parser=parse_rating,
    )

    print("\nAll files converted successfully!")


if __name__ == "__main__":
    main()