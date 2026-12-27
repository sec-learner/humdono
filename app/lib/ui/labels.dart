import '../app_state.dart';

typedef Lab = Map<String, (String, String)>;
Map<String, String> say(AppState a, Lab l) => l.map((k, v) => MapEntry(k, a.tr(v.$1, v.$2)));

const Lab needs = {'rest': ('Aaram', 'Rest'), 'chai': ('Chai', 'Tea'), 'alone': ('Akela waqt', 'Time alone'), 'talk': ('Baat', 'To talk')};
const Lab dayMoods = {'good': ('Achha', 'Good'), 'tired': ('Thakaan', 'Tired'), 'stress': ('Stress', 'Stressed'), 'talk': ('Baat karni hai', 'Want to talk')};
const Lab symptoms = {
  'cramps': ('Pet dard', 'Stomach pain'), 'back': ('Kamar dard', 'Back pain'), 'head': ('Sar dard', 'Headache'), 'tired': ('Thakaan', 'Tired'),
  'bloat': ('Pet phoolna', 'Bloating'), 'mood': ('Mood badalna', 'Mood changes'), 'sleep': ('Neend kam', 'Less sleep'), 'hunger': ('Bhookh zyada', 'More hungry'), 'skin': ('Pimples', 'Pimples'),
};
const symptomsEn = {'cramps': 'Cramps', 'back': 'Back pain', 'head': 'Headache', 'tired': 'Fatigue', 'bloat': 'Bloating', 'mood': 'Mood changes', 'sleep': 'Poor sleep', 'hunger': 'Increased appetite', 'skin': 'Acne'};
const Lab flows = {'1': ('Halka', 'Light'), '2': ('Beech ka', 'Medium'), '3': ('Zyada', 'Heavy')};
const Lab reminderTypes = {
  'medicine': ('Dawai', 'Medicine'), 'checkup': ('Doctor ya checkup', 'Doctor or checkup'), 'tiffin': ('Tiffin', 'Tiffin'),
  'birthday': ('Birthday', 'Birthday'), 'anniversary': ('Anniversary', 'Anniversary'), 'custom': ('Kuch aur', 'Something else'),
};
const Lab repeats = {'once': ('Ek baar', 'Once'), 'daily': ('Roz', 'Daily'), 'weekly': ('Hafte me', 'Weekly'), 'monthly': ('Mahine me', 'Monthly')};
const Lab shareLabels = {
  'phase': ('Aaj kaisa din ho sakta hai', 'How today may feel'), 'range': ('Agle period ki range', 'Next period range'), 'symptoms': ('Aaj ke symptoms', 'Today\'s symptoms'),
  'need': ('“Aaj mujhe chahiye”', '“Today I need”'), 'work': ('Mera kaam ka waqt', 'My work hours'), 'day': ('“Aaj mera din”', '“My day today”'),
  'preg': ('Pregnancy ka hafta', 'Pregnancy week'), 'shop': ('Bazaar ki list', 'Shopping list'), 'dates': ('Birthday aur checkup ki dates', 'Birthday and checkup dates'),
  'meds': ('Aaj kitni dawai li', 'Medicines taken today'), 'info': ('Zaroori jaankari card', 'Important info card'),
  'chores': ('Ghar ke kaam ki list', 'Chores list'), 'care': ('Kis din care kaam kiya', 'Days I did something caring'),
};
const Lab costs = {'free': ('Free', 'Free'), 'low': ('₹500 tak', 'Up to ₹500'), 'mid': ('₹500 se ₹3,000', '₹500 to ₹3,000'), 'high': ('Zyada', 'More')};
const Lab infoFields = {
  'blood': ('Blood group', 'Blood group'), 'allergy': ('Allergy', 'Allergies'), 'meds': ('Roz ki dawai', 'Daily medicines'), 'doctor': ('Doctor ka naam aur number', 'Doctor\'s name and number'),
  'emergency': ('Emergency me kise call karein', 'Who to call in an emergency'), 'policy': ('Health insurance number', 'Health insurance number'),
};
const Lab moods = {
  'pyar': ('Pyar', 'Love'), 'yaad': ('Yaad', 'Missing you'), 'tareef': ('Tareef', 'Praise'), 'shukriya': ('Shukriya', 'Thanks'), 'sorry': ('Manana', 'Make up'),
  'raasta': ('Aana-jaana', 'Coming home'), 'fikar': ('Fikar', 'Checking in'), 'himmat': ('Himmat', 'Courage'), 'subah': ('Subah', 'Morning'), 'raat': ('Raat', 'Night'), 'masti': ('Masti', 'Fun'),
};
const Lab openWhen = {
  'sad': ('Jab mann udaas ho', 'When you feel low'), 'miss': ('Jab meri yaad aaye', 'When you miss me'), 'angry': ('Jab mujh par gussa aaye', 'When you are angry with me'),
  'sleep': ('Jab neend na aaye', 'When you can\'t sleep'), 'proud': ('Jab khud par shak ho', 'When you doubt yourself'),
};
/// Answers to a request, by kind. Saying "not today" is always one of them.
const Map<String, Lab> replies = {
  'cook': {'yes': ('Haan, zaroor', 'Yes, sure'), 'tog': ('Saath me banayein', 'Let\'s make it together'), 'ord': ('Bahar se mangwa lein', 'Let\'s order in'), 'later': ('Aaj nahi, kal?', 'Not today, tomorrow?')},
  'bring': {'ok': ('Theek hai, le aate hain', 'Okay, will bring it'), 'got': ('Le liya', 'Got it'), 'no': ('Nahi mila, kal?', 'Couldn\'t find it, tomorrow?')},
  'way': {'wait': ('Intezaar hai', 'Waiting for you'), 'care': ('Sambhal kar aana', 'Come safely'), 'chai': ('Chai chadha di', 'Tea is on'), 'khana': ('Khana garam hai', 'Food is hot'), 'hug': ('Hug taiyaar hai', 'A hug is ready'), 'none': ('Kuch nahi, bas aa jao', 'Nothing, just come home')},
  'arrived': {'good': ('Achha hua', 'Good to know'), 'love': ('Dhyan rakhna', 'Take care')},
  'ask': {'15': ('15 minute me', 'In 15 minutes'), '30': ('Aadhe ghante me', 'In half an hour'), '60': ('Ek ghante me', 'In an hour'), 'late': ('Aaj der hogi', 'Late today'), 'tell': ('Bata denge', 'Will let you know')},
};
/// "Shall I bring anything?" is part of this message.
bool asksToBring(J x) => x['k'] == 'way' && x['st'] == 'left' && '${x['x']}'.contains(RegExp(r'laana hai\?|लाना है\?'));
Lab? repliesTo(J x) => replies[x['k'] != 'way' ? x['k'] : x['st'] == 'ask' ? 'ask' : const {'safe', 'work'}.contains(x['st']) ? 'arrived' : 'way'];
/// The answer in words. A half-done list says how far it is.
String? replyText(AppState a, J x) {
  final r = x['r'];
  if (r is! String) return null;
  if (r.startsWith('got:') && x['o'] is List) return a.tr('${(x['o'] as List).length} me se ${r.substring(4).split(',').length} le liya', 'Got ${r.substring(4).split(',').length} of ${(x['o'] as List).length}');
  final l = repliesTo(x);
  return l == null ? reactionOf(r) : say(a, l)[r];
}
/// The answers worth offering now: "nothing" only when it was asked.
Map<String, String>? offers(AppState a, J x) {
  final l = repliesTo(x);
  return l == null ? null : {if (asksToBring(x)) 'none': say(a, l)['none']!, for (final e in say(a, l).entries) if (e.key != 'none') e.key: e.value};
}
/// Kinds whose bubble has buttons of its own.
const ownButtons = {'game', 'choose', 'round', 'picks'};
const Lab groups = {
  'khana': ('Khana', 'Meals'), 'nonveg': ('Non-veg', 'Non-veg'), 'nashta': ('Nashta', 'Snacks'), 'halka': ('Halka khana', 'Light food'), 'peena': ('Peene ko', 'Drinks'), 'meetha': ('Meetha', 'Sweets'),
  'sabzi': ('Sabzi aur phal', 'Vegetables and fruit'), 'kirana': ('Kirana', 'Groceries'), 'ghar': ('Ghar ka saamaan', 'For the house'), 'pyar': ('Pyar', 'Romance'),
};
/// Rounds of "Ye ya wo": emoji, Hinglish, English, Hindi.
const rounds = {
  'khana': ('🍛', 'Khana-peena', 'Food', 'खाना-पीना'), 'ghoom': ('🧳', 'Ghoomna-phirna', 'Travel', 'घूमना-फिरना'), 'hum': ('💞', 'Hum dono', 'The two of us', 'हम दोनों'), 'kaun': ('🤭', 'Hum me se kaun?', 'Which one of us?', 'हम में से कौन?'),
  'masti': ('🤪', 'Ajeeb sawaal', 'Silly questions', 'अजीब सवाल'), 'pasand': ('⭐', 'Pasand apni apni', 'Favourites', 'पसंद अपनी अपनी'), 'ghar': ('🏡', 'Ghar ki baat', 'At home', 'घर की बात'), 'sapne': ('🌠', 'Sapne', 'Dreams', 'सपने'),
};
/// The first versions sent these four as words, and still do not know others.
const reactions = {'heart': '❤️', 'hug': '🤗', 'laugh': '😄', 'eyes': '😍'};
String? reactionOf(String? r) => reactions[r] ?? r;
String reactionKey(String emoji) => reactions.entries.where((e) => e.value == emoji).firstOrNull?.key ?? emoji;
const Lab shareNotes = {
  'meds': ('Sirf ginti, dawai ka naam nahi', 'Only the count, never the medicine name'), 'info': ('Blood group, allergy, doctor', 'Blood group, allergies, doctor'),
  'phase': ('Sirf “aaram ke din” jaisi baat, date nahi', 'Only words like “days of rest”, no dates'), 'range': ('3 se 5 din ki range, taaki tayyari ho sake', 'A 3 to 5 day range, so they can prepare'),
  'symptoms': ('Sirf aaj ke, notes kabhi nahi', 'Only today\'s, never your notes'),
};
