import 'package:material_ui/material_ui.dart';

import 'game_models.dart';

/// Built-in content for the brain games. Everything works offline.
/// Written for older adults: everyday words, no trick questions.

class QuizItem {
  const QuizItem(this.question, this.answer, this.wrong, [this.fact]);
  final String question;
  final String answer;

  /// At least 3 wrong answers (4 on Expert). Easy uses the first 2.
  final List<String> wrong;
  final String? fact;
}

class GameContent {
  static const quiz = <Difficulty, List<QuizItem>>{
    Difficulty.easy: [
      QuizItem('How many days are in a week?', '7', ['5', '10', '6']),
      QuizItem('What colour is the sky on a clear day?', 'Blue', ['Green', 'Red', 'Brown']),
      QuizItem('Which animal says "moo"?', 'Cow', ['Cat', 'Duck', 'Dog']),
      QuizItem('How many legs does a dog have?', '4', ['2', '6', '8']),
      QuizItem('Which fruit is yellow and curved?', 'Banana', ['Apple', 'Grape', 'Orange'],
          'Bananas give you energy.'),
      QuizItem('What do bees make?', 'Honey', ['Milk', 'Bread', 'Tea']),
      QuizItem('What do we use to cut paper?', 'Scissors', ['Spoon', 'Pillow', 'Cup']),
      QuizItem('Which season is the coldest?', 'Winter', ['Summer', 'Spring', 'Autumn']),
      QuizItem('What do you look at to tell the time?', 'A clock', ['A ruler', 'A kettle', 'A broom']),
      QuizItem('Which animal has a long trunk?', 'Elephant', ['Horse', 'Rabbit', 'Tiger']),
      QuizItem('How many hours are in a day?', '24', ['12', '20', '30']),
      QuizItem('What colour are most leaves?', 'Green', ['Purple', 'Blue', 'Black']),
      QuizItem('Which one can fly?', 'Bird', ['Fish', 'Cow', 'Snail']),
      QuizItem('Where do fish live?', 'In water', ['In trees', 'In the desert', 'In clouds']),
      QuizItem('Which shape is round?', 'Circle', ['Square', 'Triangle', 'Rectangle']),
      QuizItem('How many months are in a year?', '12', ['10', '7', '24']),
      QuizItem('What do you wear on your feet?', 'Shoes', ['A hat', 'Gloves', 'A scarf']),
      QuizItem('Which of these is the biggest?', 'Elephant', ['Mouse', 'Cat', 'Hen']),
      QuizItem('Which day comes after Monday?', 'Tuesday', ['Friday', 'Sunday', 'Thursday']),
      QuizItem('What do cows give us?', 'Milk', ['Wool', 'Eggs', 'Honey']),
      QuizItem('What do hens lay?', 'Eggs', ['Apples', 'Stones', 'Shells']),
      QuizItem('What is frozen water called?', 'Ice', ['Steam', 'Sand', 'Glass']),
      QuizItem('Where does the sun rise?', 'In the east', ['In the west', 'In the north', 'In the south']),
      QuizItem('How many fingers are on one hand?', '5', ['4', '6', '10']),
      QuizItem('What do we sleep on?', 'A bed', ['A table', 'A stove', 'A bike']),
    ],
    Difficulty.medium: [
      QuizItem('How many legs does a spider have?', '8', ['6', '10', '4']),
      QuizItem('Mix blue and yellow paint. What colour do you get?', 'Green', ['Purple', 'Orange', 'Pink']),
      QuizItem('Which planet do we live on?', 'Earth', ['Mars', 'Venus', 'Jupiter']),
      QuizItem('How many minutes are in an hour?', '60', ['100', '30', '50']),
      QuizItem('What is the largest ocean?', 'Pacific Ocean', ['Atlantic Ocean', 'Indian Ocean', 'Arctic Ocean']),
      QuizItem('Which animal is called the king of the jungle?', 'Lion', ['Tiger', 'Bear', 'Wolf']),
      QuizItem('What is the capital of Thailand?', 'Bangkok', ['Chiang Mai', 'Phuket', 'Pattaya']),
      QuizItem('How many days are in a leap year?', '366', ['365', '364', '360']),
      QuizItem('Which bird is a symbol of peace?', 'Dove', ['Crow', 'Eagle', 'Owl']),
      QuizItem('What do caterpillars turn into?', 'Butterflies', ['Bees', 'Spiders', 'Beetles']),
      QuizItem('At how many degrees Celsius does water boil?', '100', ['50', '80', '120']),
      QuizItem('Which instrument has black and white keys?', 'Piano', ['Violin', 'Drum', 'Flute']),
      QuizItem('How many sides does a triangle have?', '3', ['4', '5', '6']),
      QuizItem('What is the main language of Brazil?', 'Portuguese', ['Spanish', 'English', 'French']),
      QuizItem('How many players does a football team have on the field?', '11', ['9', '7', '15']),
      QuizItem('Which country is home to the Eiffel Tower?', 'France', ['Italy', 'Spain', 'Germany']),
      QuizItem('What is the tallest animal?', 'Giraffe', ['Elephant', 'Camel', 'Horse']),
      QuizItem('Who painted the Mona Lisa?', 'Leonardo da Vinci', ['Pablo Picasso', 'Vincent van Gogh', 'Claude Monet']),
      QuizItem('How many continents are there?', '7', ['5', '6', '8']),
      QuizItem('Which month has the fewest days?', 'February', ['April', 'June', 'November']),
      QuizItem('What is the largest animal on Earth?', 'Blue whale', ['Elephant', 'Giraffe', 'Hippo']),
      QuizItem('What do pandas mostly eat?', 'Bamboo', ['Fish', 'Meat', 'Bananas']),
      QuizItem('Which star gives Earth its daylight?', 'The Sun', ['The Moon', 'The North Star', 'Mars']),
      QuizItem('How many weeks are in a year?', '52', ['48', '50', '56']),
      QuizItem('Which animal is known for its black and white stripes?', 'Zebra', ['Panda', 'Tiger', 'Cow']),
    ],
    Difficulty.hard: [
      QuizItem('Which planet is called the Red Planet?', 'Mars', ['Venus', 'Jupiter', 'Saturn']),
      QuizItem('What is the capital of Australia?', 'Canberra', ['Sydney', 'Melbourne', 'Perth']),
      QuizItem('In which year did people first land on the Moon?', '1969', ['1959', '1972', '1965']),
      QuizItem('What is the chemical symbol for gold?', 'Au', ['Ag', 'Gd', 'Go']),
      QuizItem('Which ocean lies between Africa and Australia?', 'Indian Ocean', ['Atlantic Ocean', 'Pacific Ocean', 'Arctic Ocean']),
      QuizItem('Who wrote "Romeo and Juliet"?', 'William Shakespeare', ['Charles Dickens', 'Jane Austen', 'Mark Twain']),
      QuizItem('How many bones are in the adult human body?', '206', ['186', '226', '306']),
      QuizItem('What is the hardest natural material?', 'Diamond', ['Gold', 'Iron', 'Granite']),
      QuizItem('Which is the largest planet in our solar system?', 'Jupiter', ['Saturn', 'Neptune', 'Earth']),
      QuizItem('What is the capital of Japan?', 'Tokyo', ['Kyoto', 'Osaka', 'Seoul']),
      QuizItem('Which is the smallest planet in our solar system?', 'Mercury', ['Mars', 'Venus', 'Earth']),
      QuizItem('Who discovered penicillin?', 'Alexander Fleming', ['Louis Pasteur', 'Marie Curie', 'Isaac Newton']),
      QuizItem('At how many degrees Fahrenheit does water freeze?', '32', ['0', '12', '100']),
      QuizItem('Which is the largest country by area?', 'Russia', ['Canada', 'China', 'Brazil']),
      QuizItem('How many strings does a violin have?', '4', ['5', '6', '3']),
      QuizItem('What is the square root of 81?', '9', ['8', '7', '11']),
      QuizItem('Which metal is liquid at room temperature?', 'Mercury', ['Iron', 'Silver', 'Aluminium']),
      QuizItem('Who was the first person to walk on the Moon?', 'Neil Armstrong', ['Buzz Aldrin', 'Yuri Gagarin', 'John Glenn']),
      QuizItem('In which city is the Colosseum?', 'Rome', ['Athens', 'Paris', 'Madrid']),
      QuizItem('How many sides does a hexagon have?', '6', ['5', '7', '8']),
      QuizItem('Which gas makes up most of the air we breathe?', 'Nitrogen', ['Oxygen', 'Carbon dioxide', 'Hydrogen']),
      QuizItem('In which ocean did the Titanic sink?', 'Atlantic Ocean', ['Pacific Ocean', 'Indian Ocean', 'Arctic Ocean']),
      QuizItem('Which country gave the Statue of Liberty to the USA?', 'France', ['England', 'Italy', 'Spain']),
      QuizItem('What is the capital of Canada?', 'Ottawa', ['Toronto', 'Vancouver', 'Montreal']),
      QuizItem('Who composed "Für Elise"?', 'Beethoven', ['Mozart', 'Bach', 'Chopin']),
    ],
    Difficulty.expert: [
      QuizItem('What is the capital of New Zealand?', 'Wellington', [
        'Auckland',
        'Christchurch',
        'Sydney',
        'Hamilton',
      ]),
      QuizItem('Which planet has the most moons we know of?', 'Saturn', [
        'Jupiter',
        'Mars',
        'Neptune',
        'Uranus',
      ]),
      QuizItem('Who painted "The Starry Night"?', 'Vincent van Gogh', [
        'Claude Monet',
        'Pablo Picasso',
        'Salvador Dalí',
        'Rembrandt',
      ]),
      QuizItem('What is the longest river in the world?', 'Nile', [
        'Amazon',
        'Mekong',
        'Yangtze',
        'Mississippi',
      ]),
      QuizItem('How many hearts does an octopus have?', '3', [
        '1',
        '2',
        '4',
        '8',
      ]),
      QuizItem('What is the chemical symbol for iron?', 'Fe', [
        'Ir',
        'In',
        'Fr',
        'Io',
      ]),
      QuizItem('In which country are the pyramids of Giza?', 'Egypt', [
        'Mexico',
        'Peru',
        'Jordan',
        'Sudan',
      ]),
      QuizItem('Which is the largest desert in Africa?', 'Sahara', [
        'Kalahari',
        'Gobi',
        'Namib',
        'Atacama',
      ]),
      QuizItem('Who wrote "Pride and Prejudice"?', 'Jane Austen', [
        'Charlotte Brontë',
        'Charles Dickens',
        'Virginia Woolf',
        'George Eliot',
      ]),
      QuizItem('How many keys does a standard piano have?', '88', [
        '76',
        '92',
        '64',
        '100',
      ]),
      QuizItem('What is the capital of Vietnam?', 'Hanoi', [
        'Ho Chi Minh City',
        'Da Nang',
        'Hue',
        'Vientiane',
      ]),
      QuizItem(
        'Which blood type can be given to almost anyone?',
        'O negative',
        ['AB positive', 'A positive', 'B negative', 'AB negative'],
      ),
      QuizItem('In which year did the Second World War end?', '1945', [
        '1944',
        '1939',
        '1950',
        '1918',
      ]),
      QuizItem('What is the tallest mountain in the world?', 'Mount Everest', [
        'K2',
        'Kilimanjaro',
        'Mont Blanc',
        'Mount Fuji',
      ]),
      QuizItem('Which organ cleans the blood in the body?', 'Kidneys', [
        'Lungs',
        'Heart',
        'Stomach',
        'Brain',
      ]),
      QuizItem('Who invented the telephone?', 'Alexander Graham Bell', [
        'Thomas Edison',
        'Nikola Tesla',
        'Guglielmo Marconi',
        'Samuel Morse',
      ]),
      QuizItem('What is 15% of 200?', '30', ['15', '20', '35', '45']),
      QuizItem('Which river flows through Bangkok?', 'Chao Phraya', [
        'Mekong',
        'Ping',
        'Nan',
        'Mae Klong',
      ]),
      QuizItem('How many players are on a volleyball team on court?', '6', [
        '5',
        '7',
        '9',
        '11',
      ]),
      QuizItem('Which country has the most people?', 'India', [
        'China',
        'USA',
        'Indonesia',
        'Brazil',
      ]),
      QuizItem('What is the freezing point of water in Celsius?', '0', [
        '32',
        '-10',
        '10',
        '4',
      ]),
      QuizItem('Who was the first woman to win a Nobel Prize?', 'Marie Curie', [
        'Florence Nightingale',
        'Rosalind Franklin',
        'Ada Lovelace',
        'Mother Teresa',
      ]),
    ],
  };

  /// "Finish the saying": start of the saying, the ending, wrong endings.
  static const sayings = <Difficulty, List<QuizItem>>{
    Difficulty.easy: [
      QuizItem('An apple a day keeps the …', 'doctor away', ['cat away', 'rain away', 'night away']),
      QuizItem('Better late than …', 'never', ['early', 'sorry', 'sleeping']),
      QuizItem('Practice makes …', 'perfect', ['tired', 'noise', 'friends']),
      QuizItem('Time is …', 'money', ['slow', 'short', 'late']),
      QuizItem('Home sweet …', 'home', ['house', 'honey', 'cake']),
      QuizItem('Actions speak louder than …', 'words', ['music', 'thunder', 'cars']),
      QuizItem('Two heads are better than …', 'one', ['three', 'none', 'ten']),
      QuizItem('Every cloud has a silver …', 'lining', ['spoon', 'coin', 'moon']),
      QuizItem('The early bird catches the …', 'worm', ['bus', 'fish', 'cold']),
      QuizItem('Look before you …', 'leap', ['sleep', 'eat', 'speak']),
      QuizItem('Laughter is the best …', 'medicine', ['music', 'friend', 'holiday']),
      QuizItem('Easy come, easy …', 'go', ['stay', 'run', 'sleep']),
    ],
    Difficulty.medium: [
      QuizItem('Don\'t count your chickens before they …', 'hatch', ['grow', 'sing', 'fly']),
      QuizItem('A picture is worth a thousand …', 'words', ['coins', 'pictures', 'smiles']),
      QuizItem('Where there\'s a will, there\'s a …', 'way', ['wall', 'house', 'friend']),
      QuizItem('Don\'t put all your eggs in one …', 'basket', ['box', 'pocket', 'pan']),
      QuizItem('When in Rome, do as the Romans …', 'do', ['say', 'eat', 'sing']),
      QuizItem('Rome wasn\'t built in a …', 'day', ['week', 'hurry', 'year']),
      QuizItem('You can\'t judge a book by its …', 'cover', ['size', 'title', 'price']),
      QuizItem('Absence makes the heart grow …', 'fonder', ['colder', 'bigger', 'older']),
      QuizItem('The pen is mightier than the …', 'sword', ['pencil', 'shield', 'hammer']),
      QuizItem('All that glitters is not …', 'gold', ['silver', 'new', 'bright']),
      QuizItem('A friend in need is a friend …', 'indeed', ['at home', 'for life', 'to me']),
      QuizItem('Curiosity killed the …', 'cat', ['mouse', 'dog', 'bird']),
    ],
    Difficulty.hard: [
      QuizItem('A stitch in time saves …', 'nine', ['time', 'money', 'ten']),
      QuizItem('Birds of a feather flock …', 'together', ['south', 'home', 'alone']),
      QuizItem('Don\'t cry over spilt …', 'milk', ['tea', 'water', 'juice']),
      QuizItem('People who live in glass houses shouldn\'t throw …', 'stones', ['parties', 'glass', 'balls']),
      QuizItem('A bird in the hand is worth two in the …', 'bush', ['tree', 'sky', 'nest']),
      QuizItem('Necessity is the mother of …', 'invention', ['patience', 'success', 'wisdom']),
      QuizItem('Fortune favours the …', 'bold', ['kind', 'rich', 'wise']),
      QuizItem('Still waters run …', 'deep', ['slow', 'cold', 'clear']),
      QuizItem('Too many cooks spoil the …', 'broth', ['party', 'kitchen', 'cake']),
      QuizItem('You can lead a horse to water, but you can\'t make it …', 'drink', ['swim', 'run', 'sleep']),
      QuizItem('Beggars can\'t be …', 'choosers', ['winners', 'sleepers', 'singers']),
      QuizItem('Out of sight, out of …', 'mind', ['town', 'luck', 'line']),
      QuizItem('Strike while the iron is …', 'hot', ['cold', 'new', 'wet']),
      QuizItem('The grass is always greener on the other …', 'side', ['hill', 'field', 'day']),
    ],
    Difficulty.expert: [
      QuizItem('Let sleeping dogs …', 'lie', ['bark', 'eat', 'run', 'dream']),
      QuizItem('Don\'t bite the hand that …', 'feeds you', [
        'helps you',
        'holds you',
        'pays you',
        'knows you',
      ]),
      QuizItem('Every dog has its …', 'day', [
        'bone',
        'home',
        'name',
        'friend',
      ]),
      QuizItem('Good things come to those who …', 'wait', [
        'work',
        'ask',
        'smile',
        'sleep',
      ]),
      QuizItem('Honesty is the best …', 'policy', [
        'friend',
        'medicine',
        'answer',
        'gift',
      ]),
      QuizItem('The squeaky wheel gets the …', 'grease', [
        'oil',
        'money',
        'water',
        'help',
      ]),
      QuizItem('Don\'t look a gift horse in the …', 'mouth', [
        'eye',
        'face',
        'tail',
        'stable',
      ]),
      QuizItem('Make hay while the sun …', 'shines', [
        'sets',
        'rises',
        'sleeps',
        'burns',
      ]),
      QuizItem('When the cat\'s away, the mice will …', 'play', [
        'eat',
        'hide',
        'sleep',
        'sing',
      ]),
      QuizItem('A watched pot never …', 'boils', [
        'cools',
        'breaks',
        'spills',
        'fills',
      ]),
      QuizItem('There\'s no such thing as a free …', 'lunch', [
        'ride',
        'gift',
        'meal',
        'ticket',
      ]),
      QuizItem('Barking dogs seldom …', 'bite', [
        'sleep',
        'eat',
        'run',
        'stop',
      ]),
      QuizItem('One man\'s trash is another man\'s …', 'treasure', [
        'problem',
        'dinner',
        'gift',
        'trash',
      ]),
    ],
  };

  /// Opposites: the word, its opposite, wrong choices (never synonyms of
  /// the right answer).
  static const opposites = <Difficulty, List<QuizItem>>{
    Difficulty.easy: [
      QuizItem('hot', 'cold', ['warm', 'red', 'sunny']),
      QuizItem('big', 'small', ['tall', 'round', 'heavy']),
      QuizItem('up', 'down', ['over', 'high', 'top']),
      QuizItem('day', 'night', ['morning', 'sun', 'week']),
      QuizItem('happy', 'sad', ['glad', 'funny', 'kind']),
      QuizItem('open', 'closed', ['wide', 'empty', 'new']),
      QuizItem('fast', 'slow', ['quick', 'loud', 'far']),
      QuizItem('wet', 'dry', ['cold', 'rainy', 'clean']),
      QuizItem('full', 'empty', ['big', 'heavy', 'open']),
      QuizItem('left', 'right', ['back', 'down', 'near']),
      QuizItem('in', 'out', ['on', 'at', 'up']),
      QuizItem('yes', 'no', ['maybe', 'okay', 'please']),
    ],
    Difficulty.medium: [
      QuizItem('early', 'late', ['soon', 'first', 'quick']),
      QuizItem('push', 'pull', ['press', 'throw', 'kick']),
      QuizItem('cheap', 'expensive', ['cheerful', 'small', 'old']),
      QuizItem('heavy', 'light', ['strong', 'thick', 'large']),
      QuizItem('loud', 'quiet', ['noisy', 'busy', 'clear']),
      QuizItem('rich', 'poor', ['lucky', 'busy', 'clever']),
      QuizItem('strong', 'weak', ['tall', 'tough', 'fit']),
      QuizItem('win', 'lose', ['play', 'score', 'race']),
      QuizItem('buy', 'sell', ['pay', 'shop', 'spend']),
      QuizItem('arrive', 'leave', ['reach', 'stay', 'come']),
      QuizItem('remember', 'forget', ['recall', 'think', 'learn']),
      QuizItem('safe', 'dangerous', ['careful', 'locked', 'calm']),
    ],
    Difficulty.hard: [
      QuizItem('ancient', 'modern', ['old', 'famous', 'broken']),
      QuizItem('brave', 'cowardly', ['bold', 'strong', 'proud']),
      QuizItem('accept', 'refuse', ['agree', 'receive', 'allow']),
      QuizItem('increase', 'decrease', ['grow', 'raise', 'add']),
      QuizItem('temporary', 'permanent', ['short', 'quick', 'recent']),
      QuizItem('polite', 'rude', ['kind', 'gentle', 'quiet']),
      QuizItem('victory', 'defeat', ['success', 'battle', 'prize']),
      QuizItem('shallow', 'deep', ['narrow', 'thin', 'flat']),
      QuizItem('frequent', 'rare', ['common', 'often', 'regular']),
      QuizItem('expand', 'shrink', ['stretch', 'grow', 'spread']),
      QuizItem('guilty', 'innocent', ['sorry', 'ashamed', 'wrong']),
      QuizItem('include', 'exclude', ['contain', 'add', 'invite']),
    ],
    Difficulty.expert: [
      QuizItem('generous', 'stingy', ['kind', 'wealthy', 'giving', 'humble']),
      QuizItem('optimistic', 'pessimistic', [
        'hopeful',
        'cheerful',
        'realistic',
        'nervous',
      ]),
      QuizItem('transparent', 'opaque', ['clear', 'shiny', 'thin', 'bright']),
      QuizItem('humble', 'arrogant', ['modest', 'shy', 'gentle', 'quiet']),
      QuizItem('abundant', 'scarce', ['plenty', 'rich', 'large', 'common']),
      QuizItem('vertical', 'horizontal', [
        'upright',
        'straight',
        'tall',
        'steep',
      ]),
      QuizItem('maximum', 'minimum', [
        'largest',
        'total',
        'highest',
        'average',
      ]),
      QuizItem('external', 'internal', [
        'outside',
        'surface',
        'foreign',
        'extra',
      ]),
      QuizItem('ascend', 'descend', ['climb', 'rise', 'lift', 'mount']),
      QuizItem('praise', 'criticise', ['admire', 'thank', 'reward', 'cheer']),
      QuizItem('voluntary', 'compulsory', [
        'willing',
        'free',
        'helpful',
        'optional',
      ]),
      QuizItem('fertile', 'barren', ['rich', 'green', 'fruitful', 'wet']),
      QuizItem('genuine', 'fake', ['real', 'honest', 'true', 'original']),
    ],
  };

  /// Words for Word scramble, by difficulty (longer words are harder).
  static const scrambleWords = <Difficulty, List<String>>{
    Difficulty.easy: [
      'BIRD',
      'CAKE',
      'FISH',
      'LAMP',
      'MILK',
      'TREE',
      'MOON',
      'STAR',
      'APPLE',
      'BREAD',
      'CHAIR',
      'HORSE',
      'LEMON',
      'MOUSE',
      'PIANO',
      'RIVER',
    ],
    Difficulty.medium: [
      'GARDEN',
      'PILLOW',
      'RABBIT',
      'FLOWER',
      'BASKET',
      'KETTLE',
      'CANDLE',
      'WINDOW',
      'BUTTON',
      'MIRROR',
      'ORANGE',
      'PENCIL',
      'TOMATO',
      'CARROT',
      'BRIDGE',
      'FOREST',
    ],
    Difficulty.hard: [
      'BLANKET', 'CHICKEN', 'DOLPHIN', 'KITCHEN', 'LANTERN', 'MORNING', 'PUMPKIN', 'RAINBOW',
      'SANDWICH', 'ELEPHANT', 'UMBRELLA', 'MOUNTAIN', 'HOSPITAL', 'BIRTHDAY', 'NOTEBOOK', 'PANCAKE',
    ],
    Difficulty.expert: [
      'BUTTERFLY',
      'CROCODILE',
      'TELEPHONE',
      'CHOCOLATE',
      'PINEAPPLE',
      'NEWSPAPER',
      'VEGETABLE',
      'BREAKFAST',
      'SUNFLOWER',
      'GRANDMOTHER',
      'MOTORCYCLE',
      'STRAWBERRY',
      'WATERMELON',
      'TELEVISION',
      'AEROPLANE',
      'CHRISTMAS',
      'DICTIONARY',
      'ADVENTURE',
    ],
  };

  static const weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
  ];
  static const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  /// Odd one out groups. Every word belongs to exactly one group.
  static const groups = <String, OddGroup>{
    'fruit': OddGroup('a fruit', 'fruits',
        ['Apple', 'Banana', 'Mango', 'Grape', 'Pear', 'Pineapple', 'Papaya', 'Watermelon']),
    'vegetable': OddGroup('a vegetable', 'vegetables',
        ['Carrot', 'Cabbage', 'Potato', 'Onion', 'Broccoli', 'Lettuce', 'Spinach', 'Garlic']),
    'farm': OddGroup('a farm animal', 'farm animals',
        ['Cow', 'Pig', 'Sheep', 'Goat', 'Horse', 'Buffalo']),
    'wild': OddGroup('a wild animal', 'wild animals',
        ['Lion', 'Tiger', 'Zebra', 'Giraffe', 'Monkey', 'Bear']),
    'bird': OddGroup('a bird', 'birds',
        ['Sparrow', 'Eagle', 'Parrot', 'Owl', 'Pigeon', 'Crow']),
    'sea': OddGroup('a sea animal', 'sea animals',
        ['Shark', 'Octopus', 'Crab', 'Jellyfish', 'Starfish', 'Dolphin']),
    'vehicle': OddGroup('a vehicle', 'vehicles',
        ['Car', 'Bus', 'Train', 'Bicycle', 'Boat', 'Plane', 'Taxi']),
    'furniture': OddGroup('furniture', 'furniture',
        ['Chair', 'Table', 'Bed', 'Sofa', 'Wardrobe', 'Shelf']),
    'kitchen': OddGroup('a kitchen tool', 'kitchen tools',
        ['Spoon', 'Fork', 'Knife', 'Pan', 'Kettle', 'Bowl']),
    'clothes': OddGroup('clothing', 'clothes',
        ['Shirt', 'Trousers', 'Hat', 'Sock', 'Coat', 'Scarf']),
    'colour': OddGroup('a colour', 'colours',
        ['Red', 'Blue', 'Green', 'Yellow', 'Purple', 'Pink']),
    'instrument': OddGroup('an instrument', 'instruments',
        ['Piano', 'Guitar', 'Drum', 'Violin', 'Flute', 'Trumpet']),
    'body': OddGroup('a body part', 'body parts',
        ['Hand', 'Foot', 'Nose', 'Ear', 'Knee', 'Elbow']),
    'weather': OddGroup('weather', 'weather',
        ['Rain', 'Snow', 'Wind', 'Sunshine', 'Fog', 'Thunder']),
  };

  /// Group pairs that are easy to mix up (Hard and Expert, sometimes Medium).
  static const closeGroups = <List<String>>[
    ['fruit', 'vegetable'],
    ['farm', 'wild'],
    ['bird', 'sea'],
    ['furniture', 'kitchen'],
    ['instrument', 'body'],
  ];

  /// Words for Memory words: concrete, easy to picture, all different.
  static const memoryWords = <String>[
    'Apple', 'Bread', 'Chair', 'River', 'Candle', 'Garden', 'Pillow', 'Teapot',
    'Window', 'Rabbit', 'Flower', 'Basket', 'Button', 'Hammer', 'Ladder', 'Mirror',
    'Orange', 'Pencil', 'Rocket', 'Spoon', 'Tiger', 'Umbrella', 'Violin', 'Wallet',
    'Bucket', 'Cookie', 'Drum', 'Feather', 'Guitar', 'Helmet', 'Island', 'Jacket',
    'Kettle', 'Lemon', 'Monkey', 'Necklace', 'Onion', 'Parrot', 'Radio', 'Sandal',
    'Ticket', 'Bridge', 'Carrot', 'Dolphin', 'Engine', 'Forest', 'Glove', 'Honey',
    'Lantern', 'Mango', 'Notebook', 'Peacock', 'Rainbow', 'Scarf', 'Tomato', 'Turtle',
    'Blanket', 'Clock', 'Pumpkin', 'Shell',
  ];

  /// Cards for Match pairs, grouped so Hard can use look-alike sets.
  static const pairGroups = <String, List<PairCard>>{
    'weather': [
      PairCard('Sun', Icons.wb_sunny_rounded),
      PairCard('Moon', Icons.nightlight_round),
      PairCard('Cloud', Icons.cloud_rounded),
      PairCard('Snow', Icons.ac_unit_rounded),
      PairCard('Rain', Icons.water_drop_rounded),
      PairCard('Umbrella', Icons.umbrella_rounded),
      PairCard('Star', Icons.star_rounded),
      PairCard('Storm', Icons.bolt_rounded),
    ],
    'travel': [
      PairCard('Car', Icons.directions_car_rounded),
      PairCard('Bike', Icons.directions_bike_rounded),
      PairCard('Bus', Icons.directions_bus_rounded),
      PairCard('Train', Icons.train_rounded),
      PairCard('Plane', Icons.flight_rounded),
      PairCard('Boat', Icons.sailing_rounded),
      PairCard('Motorbike', Icons.two_wheeler_rounded),
      PairCard('Taxi', Icons.local_taxi_rounded),
    ],
    'home': [
      PairCard('Bed', Icons.bed_rounded),
      PairCard('Chair', Icons.chair_rounded),
      PairCard('TV', Icons.tv_rounded),
      PairCard('Lamp', Icons.lightbulb_rounded),
      PairCard('Key', Icons.key_rounded),
      PairCard('Phone', Icons.phone_rounded),
      PairCard('Sofa', Icons.weekend_rounded),
      PairCard('Book', Icons.menu_book_rounded),
    ],
    'food': [
      PairCard('Cake', Icons.cake_rounded),
      PairCard('Pizza', Icons.local_pizza_rounded),
      PairCard('Ice cream', Icons.icecream_rounded),
      PairCard('Coffee', Icons.coffee_rounded),
      PairCard('Egg', Icons.egg_rounded),
      PairCard('Noodles', Icons.ramen_dining_rounded),
      PairCard('Bread', Icons.bakery_dining_rounded),
      PairCard('Drink', Icons.local_drink_rounded),
    ],
    'nature': [
      PairCard('Flower', Icons.local_florist_rounded),
      PairCard('Tree', Icons.park_rounded),
      PairCard('Leaf', Icons.eco_rounded),
      PairCard('Pet', Icons.pets_rounded),
      PairCard('Heart', Icons.favorite_rounded),
      PairCard('Music', Icons.music_note_rounded),
      PairCard('Camera', Icons.camera_alt_rounded),
      PairCard('Clock', Icons.watch_later_rounded),
    ],
  };
}

class OddGroup {
  const OddGroup(this.one, this.many, this.items);

  /// "a fruit" — used in "Carrot is not a fruit."
  final String one;

  /// "fruits" — used in "The others are fruits."
  final String many;
  final List<String> items;
}

class PairCard {
  const PairCard(this.name, this.icon);
  final String name;
  final IconData icon;
}
