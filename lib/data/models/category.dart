import 'package:flutter/material.dart';

class JobCategory {
  final String id;
  final String name;
  final IconData icon;
  final String description;

  const JobCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.description,
  });

  static const List<JobCategory> defaultCategories = [
    JobCategory(
      id: 'gasfiteria',
      name: 'Gasfitería',
      icon: Icons.plumbing,
      description: 'Fugas, cañerías, grifería e inodoros',
    ),
    JobCategory(
      id: 'electricidad',
      name: 'Electricidad',
      icon: Icons.electric_bolt,
      description: 'Cortocircuitos, cableado y luminarias',
    ),
    JobCategory(
      id: 'cerrajeria',
      name: 'Cerrajería',
      icon: Icons.lock_open,
      description: 'Aperturas de emergencia y chapas',
    ),
    JobCategory(
      id: 'pintura',
      name: 'Pintura',
      icon: Icons.format_paint,
      description: 'Interiores, fachadas y empastado',
    ),
    JobCategory(
      id: 'limpieza',
      name: 'Limpieza',
      icon: Icons.cleaning_services,
      description: 'Profunda para hogar y oficinas',
    ),
    JobCategory(
      id: 'carpinteria',
      name: 'Carpintería',
      icon: Icons.handyman,
      description: 'Muebles, puertas y melamine',
    ),
    JobCategory(
      id: 'albanileria',
      name: 'Albañilería',
      icon: Icons.foundation,
      description: 'Tarrajeo, pisos y refacciones',
    ),
    JobCategory(
      id: 'electrodomesticos',
      name: 'Línea Blanca',
      icon: Icons.kitchen,
      description: 'Lavadoras, refrigeradoras y hornos',
    ),
    JobCategory(
      id: 'aire_acondicionado',
      name: 'Aire y Frío',
      icon: Icons.ac_unit,
      description: 'Aire acondicionado, ventilación y carga',
    ),
    JobCategory(
      id: 'vidrieria',
      name: 'Vidriería',
      icon: Icons.window,
      description: 'Ventanas, mamparas, espejos y aluminio',
    ),
    JobCategory(
      id: 'jardineria',
      name: 'Jardinería',
      icon: Icons.yard,
      description: 'Poda, césped y áreas verdes',
    ),
    JobCategory(
      id: 'fumigacion',
      name: 'Fumigación',
      icon: Icons.pest_control,
      description: 'Control de plagas y desinfección',
    ),
    JobCategory(
      id: 'soldadura',
      name: 'Soldadura',
      icon: Icons.construction,
      description: 'Rejas, portones y estructuras metálicas',
    ),
    JobCategory(
      id: 'mudanza',
      name: 'Flete y Mudanza',
      icon: Icons.local_shipping,
      description: 'Traslados locales y carga de muebles',
    ),
  ];
}
