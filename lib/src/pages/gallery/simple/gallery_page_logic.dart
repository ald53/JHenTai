import '../../base/base_page_logic.dart';
import 'gallery_page_state.dart';
import '../../../database/dao/gallery_history_dao.dart';

class GalleryPageLogic extends BasePageLogic {
  late final visitedIds=GalleryHistoryDao.watchVisited();
  @override
  bool get useSearchConfig => true;

  @override
  final GalleryPageState state = GalleryPageState();
}
