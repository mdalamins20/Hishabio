import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/category_model.dart';
import '../../providers/categories_provider.dart';
import '../../core/theme/app_theme.dart';
import 'package:uuid/uuid.dart';

class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({super.key});

  @override
  ConsumerState<CategoryManagementScreen> createState() => _CategoryManagementScreenState();
}

class _CategoryManagementScreenState extends ConsumerState<CategoryManagementScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final expenseCategories = categories.where((c) => !c.isIncome).toList();
    final incomeCategories = categories.where((c) => c.isIncome).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text('MANAGE CATEGORIES', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.primaryColor,
          labelColor: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          unselectedLabelColor: Colors.grey,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1),
          tabs: const [
            Tab(text: 'EXPENSE'),
            Tab(text: 'INCOME'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCategoryList(expenseCategories, false, isDark),
          _buildCategoryList(incomeCategories, true, isDark),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: () => _showCategoryDialog(context, ref, isIncomeDefault: _tabController.index == 1),
        backgroundColor: AppTheme.secondaryColor,
        child: const Icon(Icons.add, color: Colors.white, size: 32),
      ),
    );
  }

  Widget _buildCategoryList(List<CategoryModel> categories, bool isIncome, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isIncome ? 'Income Sources' : 'Expense Groups',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isIncome ? AppTheme.secondaryColor : AppTheme.primaryColor,
                ),
              ),
              Text('${categories.length} Categories', style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.5,
            ),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              final cat = categories[index];
              return _buildCategoryCard(cat, isDark);
            },
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildCategoryCard(CategoryModel cat, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Color(cat.colorValue).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                // ignore: non_const_argument_for_const_parameter
                child: Icon(IconData(cat.iconCodePoint, fontFamily: 'MaterialIcons'), color: Color(cat.colorValue), size: 20),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => _showCategoryDialog(context, ref, category: cat, isIncomeDefault: cat.isIncome),
                    child: const Icon(Icons.edit_outlined, size: 16, color: Colors.grey),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => ref.read(categoriesProvider.notifier).deleteCategory(cat.id),
                    child: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                  ),
                ],
              ),
            ],
          ),
          const Spacer(),
          Text(
            cat.name,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : AppTheme.primaryColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _showCategoryDialog(BuildContext context, WidgetRef ref, {CategoryModel? category, bool isIncomeDefault = false}) {
    final nameController = TextEditingController(text: category?.name);
    bool isIncome = category?.isIncome ?? isIncomeDefault;
    int colorValue = category?.colorValue ?? AppTheme.primaryColor.toARGB32();
    int iconCode = category?.iconCodePoint ?? Icons.category.codePoint;

    final List<IconData> iconPack = [
      Icons.category, Icons.restaurant, Icons.shopping_cart, Icons.directions_car,
      Icons.home, Icons.medical_services, Icons.school, Icons.movie,
      Icons.sports_esports, Icons.work, Icons.account_balance_wallet, Icons.attach_money,
      Icons.fastfood, Icons.local_gas_station, Icons.flight, Icons.phone_android,
      Icons.fitness_center, Icons.child_care, Icons.pets, Icons.build,
      Icons.electric_bolt, Icons.water_drop, Icons.wifi, Icons.card_giftcard,
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            final isDark = theme.brightness == Brightness.dark;
            final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

            return Container(
              padding: EdgeInsets.only(bottom: bottomPadding + 24, left: 24, right: 24, top: 24),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(category == null ? 'New Category' : 'Edit Category', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor)),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Text('CATEGORY NAME', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      hintText: 'e.g. Travel',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF0F172A) : Colors.grey[100],
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Type (Income?)', style: TextStyle(fontWeight: FontWeight.bold)),
                      Switch(
                        value: isIncome,
                        onChanged: (val) => setState(() => isIncome = val),
                        activeThumbColor: AppTheme.secondaryColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('CHOOSE ICON', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 120,
                    child: GridView.builder(
                      shrinkWrap: true,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 6,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: iconPack.length,
                      itemBuilder: (context, index) {
                        final icon = iconPack[index];
                        final isSelected = iconCode == icon.codePoint;
                        return GestureDetector(
                          onTap: () => setState(() => iconCode = icon.codePoint),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected ? Color(colorValue).withValues(alpha: 0.2) : (isDark ? Colors.white10 : Colors.grey[200]),
                              shape: BoxShape.circle,
                              border: isSelected ? Border.all(color: Color(colorValue), width: 2) : null,
                            ),
                            child: Icon(icon, color: isSelected ? Color(colorValue) : Colors.grey, size: 20),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('CHOOSE COLOR', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      Colors.red, Colors.green, Colors.blue, Colors.orange, Colors.purple, 
                      Colors.teal, Colors.indigo, Colors.pink, Colors.amber, Colors.cyan
                    ].map((color) => GestureDetector(
                      onTap: () => setState(() => colorValue = color.toARGB32()),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: colorValue == color.toARGB32() ? Border.all(color: Colors.white, width: 3) : null,
                          boxShadow: colorValue == color.toARGB32() ? [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 4))] : null,
                        ),
                        child: colorValue == color.toARGB32() ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                      ),
                    )).toList(),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (nameController.text.isNotEmpty) {
                          final newCat = CategoryModel(
                            id: category?.id ?? const Uuid().v4(),
                            name: nameController.text.trim(),
                            iconCodePoint: iconCode,
                            colorValue: colorValue,
                            isIncome: isIncome,
                          );
                          if (category == null) {
                            ref.read(categoriesProvider.notifier).addCategory(newCat);
                          } else {
                            ref.read(categoriesProvider.notifier).updateCategory(newCat);
                          }
                          Navigator.pop(context);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: const Text('SAVE CATEGORY', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
