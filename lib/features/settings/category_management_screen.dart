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


    final expenseCategories = categories.where((c) => !c.isIncome).toList();
    final incomeCategories = categories.where((c) => c.isIncome).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        systemOverlayStyle: theme.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: theme.colorScheme.onSurface,
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: Text('MANAGE CATEGORIES', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: theme.colorScheme.primary,
          labelColor: theme.colorScheme.primary,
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
          _buildCategoryList(expenseCategories, false, theme),
          _buildCategoryList(incomeCategories, true, theme),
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

  Widget _buildCategoryList(List<CategoryModel> categories, bool isIncome, ThemeData theme) {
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
              return _buildCategoryCard(cat, theme);
            },
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildCategoryCard(CategoryModel cat, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 8)],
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
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: theme.colorScheme.onSurface),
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
      // Core & General
      Icons.category, Icons.star, Icons.favorite, Icons.label, Icons.bookmark,
      Icons.flag, Icons.push_pin, Icons.campaign, Icons.explore, Icons.extension,
      
      // Money & Finance
      Icons.account_balance_wallet, Icons.attach_money, Icons.account_balance, Icons.credit_card, 
      Icons.savings, Icons.currency_bitcoin, Icons.currency_exchange, Icons.monetization_on, 
      Icons.receipt_long, Icons.point_of_sale, Icons.payments, Icons.price_check, Icons.shopping_basket,
      
      // Food & Dining
      Icons.restaurant, Icons.fastfood, Icons.local_pizza, Icons.local_cafe, Icons.local_bar, 
      Icons.cake, Icons.icecream, Icons.emoji_food_beverage, Icons.liquor, Icons.bakery_dining, 
      Icons.breakfast_dining, Icons.brunch_dining, Icons.dinner_dining, Icons.egg, Icons.kebab_dining, 
      Icons.local_dining, Icons.ramen_dining, Icons.soup_kitchen, Icons.tapas, Icons.wine_bar,
      
      // Transport & Auto
      Icons.directions_car, Icons.local_gas_station, Icons.flight, Icons.commute, Icons.directions_bus, 
      Icons.directions_transit, Icons.directions_bike, Icons.directions_boat, Icons.two_wheeler, 
      Icons.electric_car, Icons.local_taxi, Icons.motorcycle, Icons.subway, Icons.train, Icons.tram, 
      Icons.flight_takeoff, Icons.agriculture, Icons.rv_hookup, Icons.pedal_bike, Icons.moped,
      
      // Shopping & Groceries
      Icons.shopping_cart, Icons.shopping_bag, Icons.store, Icons.local_mall, Icons.local_grocery_store, 
      Icons.checkroom, Icons.stroller, Icons.dry_cleaning, Icons.card_giftcard, Icons.diamond, 
      Icons.watch, Icons.face, Icons.face_retouching_natural, Icons.loyalty, Icons.sell,
      
      // Home & Utilities
      Icons.home, Icons.electric_bolt, Icons.water_drop, Icons.wifi, Icons.phone, 
      Icons.power, Icons.plumbing, Icons.roofing, Icons.iron, Icons.kitchen, 
      Icons.living, Icons.microwave, Icons.bed, Icons.weekend, Icons.chair, 
      Icons.coffee_maker, Icons.countertops, Icons.deck, Icons.yard, Icons.ac_unit, Icons.hvac,
      
      // Health & Beauty
      Icons.medical_services, Icons.fitness_center, Icons.local_hospital, Icons.health_and_safety, 
      Icons.medication, Icons.healing, Icons.spa, Icons.wheelchair_pickup, Icons.monitor_weight, 
      Icons.sports_gymnastics, Icons.sports_martial_arts, Icons.bloodtype, Icons.masks, 
      Icons.vaccines, Icons.clean_hands,
      
      // Family & Care
      Icons.child_care, Icons.child_friendly, Icons.pets, Icons.family_restroom, 
      Icons.pregnant_woman, Icons.baby_changing_station, Icons.volunteer_activism,
      
      // Entertainment & Leisure
      Icons.movie, Icons.sports_esports, Icons.music_note, Icons.sports_soccer, Icons.sports_basketball, 
      Icons.sports_tennis, Icons.sports_golf, Icons.casino, Icons.park, Icons.camera_alt, 
      Icons.palette, Icons.sports_baseball, Icons.sports_cricket, Icons.sports_rugby, 
      Icons.sports_volleyball, Icons.skateboarding, Icons.surfing, Icons.snowboarding, 
      Icons.sailing, Icons.kayaking,
      
      // Education & Work
      Icons.school, Icons.work, Icons.menu_book, Icons.laptop_mac, Icons.computer, 
      Icons.desktop_mac, Icons.business, Icons.cases, Icons.science, Icons.biotech, 
      Icons.engineering, Icons.gavel, Icons.architecture, Icons.draw, Icons.cast_for_education, 
      Icons.history_edu, Icons.local_library,
      
      // Tech & Misc
      Icons.build, Icons.phone_android, Icons.tablet_mac, Icons.headset, Icons.speaker, 
      Icons.mouse, Icons.keyboard, Icons.print, Icons.camera, Icons.videocam, 
      Icons.cloud, Icons.memory, Icons.security, Icons.shield
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

            return Container(
              padding: EdgeInsets.only(bottom: bottomPadding + 24, left: 24, right: 24, top: 24),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(category == null ? 'New Category' : 'Edit Category', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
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
                      fillColor: theme.colorScheme.surfaceContainer,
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
                    height: 200,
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
                              color: isSelected ? Color(colorValue).withValues(alpha: 0.2) : theme.colorScheme.surfaceContainer,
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
              ),
            );
          },
        );
      },
    );
  }
}
