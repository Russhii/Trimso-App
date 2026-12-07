import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

class TermsAndConditionsPage extends StatelessWidget {
  final bool showAcceptButton;

  const TermsAndConditionsPage({
    super.key,
    this.showAcceptButton = false,
  });

  static const Color primaryTeal = Color(0xFF147D73);
  static const Color lightTeal = Color(0xFF34D195);
  static const Color bgLight = Color(0xFFF8FAFC);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

  Future<void> _launchEmail() async {
    final uri = Uri(scheme: 'mailto', path: 'trimso.co@gmail.com');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: primaryTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Terms & Conditions',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeaderCard(),
                      const SizedBox(height: 16),
                      _buildBeforeYouPayCard(),
                      const SizedBox(height: 16),
                      ..._sections.map((section) => _buildSectionCard(section)),
                      _buildGrievanceCard(),
                      ..._trailingSections
                          .map((section) => _buildSectionCard(section)),
                      _buildFooterBanner(),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (showAcceptButton)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(
                      'I Agree & Continue',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryTeal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeaderCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [primaryTeal, Color(0xFF0E5A53)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryTeal.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.gavel_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TRIMSO – TERMS & CONDITIONS',
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Effective Date: 07 December 2026  •  Last Updated: 07 December 2026',
                      style: GoogleFonts.poppins(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Welcome to Trimso!\n\n'
            'Trimso is an online salon discovery and appointment-booking platform that connects customers with independent salons, beauty parlours and grooming service providers.\n\n'
            'By downloading, accessing or using the Trimso mobile application or website, you agree to these Terms & Conditions. Please read them carefully before using our services.',
            style: GoogleFonts.poppins(
              color: Colors.white.withValues(alpha: 0.94),
              fontSize: 13,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBeforeYouPayCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFDE68A), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: Color(0xFFB45309),
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                'Before You Pay – Please Read',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF92400E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'You are paying a Trimso platform fee of a displayed amount for booking facilitation. Applicable GST, if any, will be shown separately before payment.',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: textDark,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          ...[
            'This fee is charged by Trimso and is separate from the salon\'s service charges.',
            'Payment for salon services must be made directly to the salon.',
            'Your appointment is subject to salon availability and confirmation.',
            'The Trimso platform fee is generally non-refundable after successful booking confirmation, except in cases such as an unconfirmed booking, duplicate payment, salon cancellation, or where a refund is required by law.',
            'The salon is independently responsible for service quality, pricing, hygiene and applicable taxes on its services.',
            'Trimso facilitates appointment booking and does not directly provide salon services.',
          ].map(
            (bullet) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ',
                      style: TextStyle(
                        color: Color(0xFFB45309),
                        fontWeight: FontWeight.bold,
                      )),
                  Expanded(
                    child: Text(
                      bullet,
                      style: GoogleFonts.poppins(
                        fontSize: 12.2,
                        color: textDark,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'By proceeding, you confirm that you have checked your appointment details and agree to the Booking Terms & Conditions and Privacy Policy.',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF92400E),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard(_TermsSection section) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.title,
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: primaryTeal,
            ),
          ),
          const SizedBox(height: 8),
          ...section.paragraphs.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                p,
                style: GoogleFonts.poppins(
                  fontSize: 12.8,
                  color: textDark,
                  height: 1.55,
                ),
              ),
            ),
          ),
          if (section.bullets.isNotEmpty)
            ...section.bullets.map(
              (b) => Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• ',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: primaryTeal,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        b,
                        style: GoogleFonts.poppins(
                          fontSize: 12.6,
                          color: textGray,
                          height: 1.48,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGrievanceCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '16. GRIEVANCE REDRESSAL',
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: primaryTeal,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Customers may contact Trimso for complaints relating to:',
            style: GoogleFonts.poppins(
              fontSize: 12.8,
              color: textDark,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 6),
          ...[
            'Booking errors.',
            'Platform fee payments.',
            'Failed transactions.',
            'Duplicate payments.',
            'Technical problems.',
            'Platform-related issues.',
          ].map(
            (b) => Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ',
                      style: GoogleFonts.poppins(
                          color: primaryTeal, fontWeight: FontWeight.bold)),
                  Expanded(
                    child: Text(
                      b,
                      style: GoogleFonts.poppins(
                          fontSize: 12.6, color: textGray, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bgLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Grievance Officer: Rushi Sir',
                  style: GoogleFonts.poppins(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    style: GoogleFonts.poppins(fontSize: 12.8, color: textDark),
                    children: [
                      const TextSpan(text: 'Email: '),
                      TextSpan(
                        text: 'trimso.co@gmail.com',
                        style: GoogleFonts.poppins(
                          color: primaryTeal,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()..onTap = _launchEmail,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Phone: nil',
                  style: GoogleFonts.poppins(fontSize: 12.8, color: textDark),
                ),
                const SizedBox(height: 4),
                Text(
                  'Registered Office: Kavathe Mahankal, Sangli',
                  style: GoogleFonts.poppins(fontSize: 12.8, color: textDark),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Trimso shall acknowledge consumer complaints within 48 hours and endeavour to resolve them within one month, in accordance with applicable requirements.',
            style: GoogleFonts.poppins(
              fontSize: 12.8,
              color: textDark,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: primaryTeal.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryTeal.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(
            'Thank you for choosing Trimso.',
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: primaryTeal,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Your salon appointments, made simpler.',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: textGray,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _TermsSection {
  final String title;
  final List<String> paragraphs;
  final List<String> bullets;

  const _TermsSection({
    required this.title,
    this.paragraphs = const [],
    this.bullets = const [],
  });
}

const List<_TermsSection> _sections = [
  _TermsSection(
    title: '1. DEFINITIONS',
    bullets: [
      'Trimso: Refers to the Trimso platform, its application, website and operating company.',
      'Customer/User: Any individual accessing or using Trimso.',
      'Salon/Service Provider: An independent salon, beauty parlour or grooming business listed on Trimso.',
      'Platform Fee: The fee charged by Trimso for providing appointment-booking and technology-platform services.',
      'Booking: An appointment request made by a customer through Trimso.',
    ],
  ),
  _TermsSection(
    title: '2. NATURE OF TRIMSO\'S SERVICES',
    paragraphs: [
      '2.1. Trimso operates as a technology-based appointment discovery and booking platform.',
      '2.2. Trimso facilitates connections between customers and independent salon service providers.',
      '2.3. Trimso does not own, operate, manage or directly provide salon, beauty, grooming or personal-care services.',
      '2.4. All salon services are independently provided by the respective salons.',
      '2.5. Trimso is not a party to the actual service arrangement between the customer and the salon, except for its own platform-related obligations.',
    ],
  ),
  _TermsSection(
    title: '3. PLATFORM FEE',
    paragraphs: [
      '3.1. Trimso may charge a non-refundable platform fee of a certain amount per booking or such other amount as displayed in the application before payment.',
      '3.2. The platform fee is charged for providing digital booking facilities, appointment management, platform access and related technology services.',
      '3.3. The platform fee is separate from the charges imposed by the salon for its services.',
      '3.4. The customer shall be informed of the applicable platform fee and taxes before completing payment.',
      '3.5. Payment of the platform fee does not constitute payment for any salon service.',
      '3.6. The platform fee is payable irrespective of the salon\'s service charges, unless otherwise expressly stated.',
    ],
  ),
  _TermsSection(
    title: '4. NO-REFUND POLICY – PLATFORM FEE',
    paragraphs: [
      '4.1. All platform fees successfully paid to Trimso are non-refundable and non-transferable, except where a refund is required under applicable law or these Terms.',
      '4.2. Platform fees shall generally not be refunded in the following circumstances:',
    ],
    bullets: [
      'Customer voluntarily cancels a confirmed appointment.',
      'Customer fails to attend the scheduled appointment (no-show).',
      'Customer changes their mind after booking.',
      'Customer arrives late and the salon is unable to accommodate them.',
      'Customer is dissatisfied with the salon\'s service, staff or experience.',
      'Customer changes the selected salon, service or appointment time after confirmation.',
    ],
  ),
  _TermsSection(
    title: '4.3 – 4.5. PLATFORM FEE EXCEPTIONS & STATUTORY RIGHTS',
    paragraphs: [
      '4.3. If a salon cancels a confirmed appointment, the customer may be eligible for a refund or other appropriate resolution of the platform fee, depending on the circumstances.',
      '4.4. If a booking fails, is not confirmed, or the platform fee is charged more than once for the same transaction, Trimso will investigate and process any refund due under applicable law and the circumstances of the transaction.',
      '4.5. Nothing in this policy excludes any refund, remedy or consumer right that cannot legally be excluded.',
    ],
  ),
  _TermsSection(
    title: '5. SALON SERVICES AND RESPONSIBILITIES',
    paragraphs: [
      '5.1. All salons listed on Trimso operate independently.',
      '5.2. The salon is solely responsible for:',
    ],
    bullets: [
      'Actual delivery of salon services.',
      'Quality and standard of services.',
      'Hygiene, sanitation and cleanliness.',
      'Staff qualifications and conduct.',
      'Service pricing and additional charges.',
      'Availability of appointment slots.',
      'Accuracy of service descriptions.',
      'Compliance with applicable laws and licences.',
      'Customer satisfaction and service-related complaints.',
    ],
  ),
  _TermsSection(
    title: '5.3 – 5.5. VERIFICATION & COMPLAINT ASSISTANCE',
    paragraphs: [
      '5.3. Customers are advised to verify the service details, prices and any additional charges directly with the salon before accepting a service.',
      '5.4. Trimso does not guarantee the quality, results or suitability of services provided by independent salons.',
      '5.5. Trimso will, however, make reasonable efforts to assist customers in reporting and resolving booking-related issues.',
    ],
  ),
  _TermsSection(
    title: '6. SALON TAXES AND GST RESPONSIBILITY',
    paragraphs: [
      '6.1. Each salon is an independent service provider and is solely responsible for determining, collecting, reporting and paying applicable taxes on the salon services it provides.',
      '6.2. Trimso shall not be responsible for the GST, income tax, professional tax or other statutory taxes payable by independent salons on their salon-service revenue.',
      '6.3. The salon shall issue the appropriate invoice or receipt for the salon services directly to the customer, wherever required under applicable law.',
      '6.4. Trimso\'s responsibility for taxes is limited to its own taxable services, including platform fees and other revenue earned by Trimso.',
      '6.5. Applicable GST on Trimso\'s platform fee, where chargeable, will be displayed separately or included in the disclosed total price before payment.',
      '6.6. Nothing in this clause transfers or excludes any statutory tax liability that applicable law places on Trimso.',
    ],
  ),
  _TermsSection(
    title: '7. APPOINTMENTS AND CONFIRMATIONS',
    paragraphs: [
      '7.1. A booking request is subject to salon availability and confirmation.',
      '7.2. Customers should check their booking status in the application.',
      '7.3. Trimso shall not be responsible for incorrect availability information supplied by salons, but will make reasonable efforts to address booking discrepancies.',
      '7.4. Customers should arrive at the salon at the scheduled appointment time.',
      '7.5. The salon may have its own policies regarding late arrivals, waiting times and appointment rescheduling.',
    ],
  ),
  _TermsSection(
    title: '8. CANCELLATION AND RESCHEDULING',
    paragraphs: [
      '8.1. Customers may request cancellation or rescheduling through the application, subject to the salon\'s appointment policies.',
      '8.2. Cancellation of an appointment does not automatically entitle the customer to a refund of the Trimso platform fee.',
      '8.3. Rescheduling is subject to salon availability and approval.',
      '8.4. If a salon cancels an appointment, the customer should contact Trimso through the available support channels for assistance.',
      '8.5. Any cancellation charges imposed by a salon must be disclosed by the salon before the customer confirms the relevant booking and must comply with applicable law.',
    ],
  ),
  _TermsSection(
    title: '9. PAYMENTS AND TRANSACTIONS',
    paragraphs: [
      '9.1. Platform fee payments may be processed through third-party payment gateways such as Razorpay, Cashfree or other authorised payment providers.',
      '9.2. Trimso does not store or directly process customers\' complete card or banking credentials unless expressly disclosed and legally permitted.',
      '9.3. Payment confirmation is subject to confirmation received from the payment gateway.',
      '9.4. In the event of a failed or pending transaction, customers should contact Trimso support with their transaction reference number.',
      '9.5. Customers must not initiate duplicate payments for the same booking without checking the payment status.',
      '9.6. Refunds, where approved or legally required, will generally be processed through the original payment method, subject to payment-provider procedures.',
    ],
  ),
  _TermsSection(
    title: '10. CUSTOMER RESPONSIBILITIES',
    paragraphs: ['Customers agree to:'],
    bullets: [
      'Provide accurate contact and booking information.',
      'Maintain the confidentiality of their login credentials.',
      'Avoid fraudulent or misleading bookings.',
      'Not misuse the application or its services.',
      'Not submit fake reviews or false complaints.',
      'Respect salon staff and business premises.',
      'Follow the salon\'s reasonable safety and hygiene requirements.',
    ],
  ),
  _TermsSection(
    title: '11. THIRD-PARTY SALON DISCLAIMER',
    paragraphs: [
      '11.1. Salon listings, service descriptions, images, prices and availability may be provided by independent salon partners.',
      '11.2. Trimso makes reasonable efforts to maintain accurate listings but does not independently guarantee every representation made by a salon.',
      '11.3. Any dispute concerning the actual salon service, service quality, staff conduct, hygiene or salon pricing should primarily be addressed with the concerned salon.',
      '11.4. Trimso may assist in facilitating communication but does not guarantee a particular outcome.',
      '11.5. Nothing in this section excludes liability imposed on Trimso under applicable consumer protection or other laws.',
    ],
  ),
  _TermsSection(
    title: '12. LIMITATION OF LIABILITY',
    paragraphs: [
      '12.1. To the maximum extent permitted by applicable law, Trimso shall not be responsible for losses arising solely from the independent acts or omissions of salon partners.',
      '12.2. Trimso shall not be liable for interruptions caused by internet connectivity, payment gateway failures, third-party technical failures or circumstances beyond its reasonable control.',
      '12.3. Trimso shall not be responsible for indirect or consequential losses to the extent such exclusion is legally permitted.',
      '12.4. These limitations do not exclude liability for fraud, wilful misconduct, negligence where legally applicable, statutory consumer rights or other liability that cannot lawfully be excluded.',
    ],
  ),
  _TermsSection(
    title: '13. ACCOUNT SUSPENSION AND TERMINATION',
    paragraphs: [
      '13.1. Trimso reserves the right to suspend or restrict accounts involved in fraudulent activity, abuse, unauthorised access or violations of these Terms.',
      '13.2. Users may request account closure through the application or customer support.',
      '13.3. Account closure does not remove any outstanding legal, financial or contractual obligations.',
    ],
  ),
  _TermsSection(
    title: '14. PRIVACY AND DATA PROTECTION',
    paragraphs: [
      '14.1. Trimso may collect and process information necessary to operate the platform, manage bookings, process payments and provide customer support.',
      '14.2. Personal information shall be handled in accordance with Trimso\'s Privacy Policy and applicable data protection laws.',
      '14.3. Customers should review the Privacy Policy before using the application.',
    ],
  ),
  _TermsSection(
    title: '15. CHANGES TO TERMS',
    paragraphs: [
      '15.1. Trimso reserves the right to update these Terms & Conditions when necessary.',
      '15.2. Material changes shall be communicated through appropriate application notifications or other suitable channels.',
      '15.3. Continued use of the application after the effective date of revised terms constitutes acceptance where such acceptance is legally valid.',
    ],
  ),
];

const List<_TermsSection> _trailingSections = [
  _TermsSection(
    title: '17. GOVERNING LAW AND JURISDICTION',
    paragraphs: [
      'These Terms & Conditions shall be governed by the laws of India.',
      'Subject to applicable consumer protection laws and the jurisdiction of competent authorities, courts at Pune, Maharashtra shall have jurisdiction over disputes arising from these Terms.',
      'Nothing in this clause restricts a consumer\'s statutory right to approach an appropriate consumer commission or other competent authority.',
    ],
  ),
  _TermsSection(
    title: '18. ACCEPTANCE OF TERMS',
    paragraphs: [
      'By registering, accessing or using Trimso and completing a booking, the customer acknowledges that they have read, understood and agreed to these Terms & Conditions.',
    ],
  ),
];
