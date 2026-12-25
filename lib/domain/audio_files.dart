/// The files of music the app plays, in folders of the computer and in the
/// clouds. The one list that everything else uses.
const audioExtensions = ['mp3', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'wav'];

final audioFile = RegExp(
  '\\.(${audioExtensions.join('|')})\$',
  caseSensitive: false,
);
