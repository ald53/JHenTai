import '../../base/base_page_logic.dart';
import 'gallery_page_state.dart';
import '../../../service/gallery_read_marks.dart';

class GalleryPageLogic extends BasePageLogic {
  late final readIds = GalleryReadMarks.watchAll();
  @override
  bool get useSearchConfig => true;

  @override
  final GalleryPageState state = GalleryPageState();
}
