/**
 * Common English given-name nicknames for share matching.
 * Each group is bidirectional (mike ↔ michael).
 */
const NICKNAME_GROUPS: string[][] = [
  ["michael", "mike", "mick", "micky", "mikey"],
  ["jennifer", "jen", "jenny", "jenn"],
  ["elizabeth", "liz", "lizzy", "beth", "betty", "eliza", "lisa"],
  ["william", "will", "bill", "billy", "liam"],
  ["robert", "rob", "bob", "bobby", "robbie"],
  ["richard", "rick", "ricky", "rich", "dick"],
  ["james", "jim", "jimmy", "jamie"],
  ["john", "johnny", "jack"],
  ["joseph", "joe", "joey"],
  ["thomas", "tom", "tommy"],
  ["christopher", "chris", "topher"],
  ["daniel", "dan", "danny"],
  ["matthew", "matt", "matty"],
  ["andrew", "andy", "drew"],
  ["jonathan", "jon", "johnny"],
  ["nicholas", "nick", "nicky"],
  ["benjamin", "ben", "benny"],
  ["alexander", "alex", "xander"],
  ["alexandra", "alex", "alexa", "sandra", "lexi"],
  ["katherine", "kate", "katie", "kathy", "cathy", "cat"],
  ["catherine", "cate", "cathy", "cat"],
  ["margaret", "maggie", "meg", "peggy", "marge"],
  ["patricia", "pat", "patty", "trish"],
  ["deborah", "deb", "debbie"],
  ["susan", "sue", "susie", "suzy"],
  ["stephanie", "steph", "stef"],
  ["rebecca", "becca", "becky"],
  ["victoria", "vicky", "vic", "tori"],
  ["samuel", "sam", "sammy"],
  ["timothy", "tim", "timmy"],
  ["edward", "ed", "eddie", "ted", "teddy"],
  ["charles", "charlie", "chuck", "chas"],
  ["anthony", "tony", "ant"],
  ["steven", "stephen", "steve", "stevie"],
  ["gregory", "greg"],
  ["patrick", "pat", "paddy"],
  ["peter", "pete"],
  ["philip", "phillip", "phil"],
  ["raymond", "ray"],
  ["gerald", "gerry", "jerry"],
  ["lawrence", "larry", "loren"],
  ["donald", "don", "donnie"],
  ["ronald", "ron", "ronnie"],
  ["kenneth", "ken", "kenny"],
  ["joshua", "josh"],
  ["nathan", "nate", "nat"],
  ["nathaniel", "nate", "nathan", "nat"],
  ["zachary", "zach", "zack"],
  ["jacob", "jake"],
  ["abigail", "abby", "gail"],
  ["amanda", "mandy"],
  ["jessica", "jess", "jessie"],
  ["nicole", "nikki", "nicky"],
  ["michelle", "shell", "mickey"],
  ["kimberly", "kim", "kimmy"],
  ["christina", "christine", "chris", "chrissy", "tina"],
  ["sophia", "sophie"],
  ["isabella", "bella", "izzy"],
  ["olivia", "liv", "livvy"],
  ["madeline", "maddie", "maddy"],
  ["caroline", "carol", "carrie"],
  ["gabriel", "gabe"],
  ["david", "dave", "davey"],
  ["jeffery", "jeffrey", "jeff"],
  ["robert", "rob", "bob"],
];

const NICKNAME_LOOKUP = new Map<string, Set<string>>();

for (const group of NICKNAME_GROUPS) {
  const set = new Set(group.map((n) => n.toLowerCase()));
  for (const name of set) {
    const existing = NICKNAME_LOOKUP.get(name) ?? new Set<string>();
    for (const other of set) existing.add(other);
    NICKNAME_LOOKUP.set(name, existing);
  }
}

/** True when a and b are the same given name or known nicknames of each other. */
export function namesAreNicknames(a: string, b: string): boolean {
  const left = a.toLowerCase().trim();
  const right = b.toLowerCase().trim();
  if (!left || !right) return false;
  if (left === right) return true;
  const group = NICKNAME_LOOKUP.get(left);
  return group?.has(right) ?? false;
}

/** Expand a token to itself plus nickname siblings (for matching). */
export function nicknameExpanded(token: string): Set<string> {
  const t = token.toLowerCase().trim();
  const out = new Set<string>([t]);
  const group = NICKNAME_LOOKUP.get(t);
  if (group) for (const n of group) out.add(n);
  return out;
}
