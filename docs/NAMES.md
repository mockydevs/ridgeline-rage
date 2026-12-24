# Names

Riders have Kenyan names. Players choose them under "Rider and names" in the start menu: by
stepping through lists with a gamepad, or by typing any name in any script.

## The rules

- Kenya has more than 40 communities, and ethnicity is a sensitive subject there. A community is
  **only a way to browse names**. It never affects skill, temper, looks, teams, missions, crime or
  police, and the game never prints a character's community beside them.
- So that no community is tied to a personality, the rivals have no fixed name in their data. A new
  profile draws theirs at random across communities and keeps them until the player changes them.
  Only their Swahili nicknames are fixed.
- Communities are listed alphabetically, under respectful names.
- No full name of a well-known real person is drawn. Add such combinations to `BLOCKED`.
- Nicknames are kind and clean, with their meaning in a comment.
- A player may type or choose any name, whatever the rider's body.

## Adding names

Everything is in `data/names/name_data.gd`. Add a name to a community's `men` or `women`, or add a
whole community (keep the alphabetical order). Only add names you know are used by that community
and gender. Usually a draw takes a first name common across Kenya and a last name from the
community; `own_first` communities take both from their own lists, the last being a man's name, as a
father's name is. Run `tests/unit/test_character_name.gd` afterwards: it checks for repeats and for
letters the game's font lacks.

## Please correct us

We will have mistakes and gaps. If a name is wrong, misplaced or missing, or a community is missing
or should be called something else, please open an issue or a pull request.
