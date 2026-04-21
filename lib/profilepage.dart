import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart' show supabaseUrl, supabaseAnonKey;

import '../utils/app_colors.dart';
import 'loginpage.dart';

class ProfilePage extends StatefulWidget {
  final String fullName;
  final String email;

  const ProfilePage({
    super.key,
    required this.fullName,
    required this.email,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final TextEditingController fullNameController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();

  final supabase = Supabase.instance.client;
  final ImagePicker imagePicker = ImagePicker();

  bool isLoading = false;
  bool isProfileLoading = true;

  String profileImageUrl = '';
  double co2Reduction = 0;
  String accountStatus = 'active';

  bool isLoggingOutAfterPasswordChange = false;

  File? localProfileImageFile;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    fullNameController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    try {
      setState(() {
        isProfileLoading = true;
      });

      final user = supabase.auth.currentUser;
      if (user == null) return;

      final profile = await supabase
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        fullNameController.text =
            (profile['full_name'] ?? widget.fullName).toString();
        phoneController.text = (profile['phone'] ?? '').toString();
        profileImageUrl = (profile['profile_image_url'] ?? '').toString();
        co2Reduction = ((profile['co2reduction'] ?? 0) as num).toDouble();
        accountStatus = (profile['status'] ?? 'active').toString();
      } else {
        fullNameController.text = widget.fullName;
        phoneController.text = '';
        profileImageUrl = '';
        co2Reduction = 0;
        accountStatus = 'active';
      }

      if (!mounted) return;
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load profile: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isProfileLoading = false;
      });
    }
  }

  Future<void> uploadProfileImage() async {
    File? previousLocalFile;

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please login first')),
        );
        return;
      }

      final XFile? pickedFile = await imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      final File? croppedImage = await cropProfileImage(pickedFile.path);
      if (croppedImage == null) return;

      previousLocalFile = localProfileImageFile;

      // 1. Instantly show local preview first
      if (!mounted) return;
      setState(() {
        isLoading = true;
        localProfileImageFile = croppedImage;
      });

      final filePath = '${user.id}/profile.jpg';

      // 2. Upload to storage
      await supabase.storage.from('profile-images').upload(
        filePath,
        croppedImage,
        fileOptions: const FileOptions(
          upsert: true,
          contentType: 'image/jpeg',
        ),
      );

      // 3. Add timestamp to avoid cache
      final publicUrl = supabase.storage.from('profile-images').getPublicUrl(filePath);
      final imageUrl = '$publicUrl?t=${DateTime.now().millisecondsSinceEpoch}';

      // 4. Save latest URL into profiles table
      await supabase.from('profiles').update({
        'profile_image_url': imageUrl,
      }).eq('id', user.id);

      if (!mounted) return;
      setState(() {
        profileImageUrl = imageUrl;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile image updated successfully')),
      );
    } catch (e) {
      if (!mounted) return;

      // revert local preview if upload fails
      setState(() {
        localProfileImageFile = previousLocalFile;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to upload profile image: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> saveProfile() async {
    try {
      setState(() {
        isLoading = true;
      });

      final user = supabase.auth.currentUser;

      if (user != null) {
        await supabase.from('profiles').update({
          'full_name': fullNameController.text.trim(),
          'phone': phoneController.text.trim(),
        }).eq('id', user.id);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update profile: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> changePassword() async {
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    final formKey = GlobalKey<FormState>();

    bool obscureOld = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSubmitting = false;

    final bool? passwordChanged = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> submitChangePassword() async {
              FocusManager.instance.primaryFocus?.unfocus();

              if (!(formKey.currentState?.validate() ?? false)) return;

              final user = supabase.auth.currentUser;
              if (user == null) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('User not logged in')),
                );
                return;
              }

              final email = user.email;
              if (email == null || email.trim().isEmpty) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Email not found for this account'),
                  ),
                );
                return;
              }

              final oldPassword = oldPasswordController.text.trim();
              final newPassword = newPasswordController.text.trim();

              if (oldPassword == newPassword) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('New password cannot be the same as old password'),
                  ),
                );
                return;
              }

              try {
                setDialogState(() {
                  isSubmitting = true;
                });

                final tempClient = SupabaseClient(
                  supabaseUrl,
                  supabaseAnonKey,
                );

                await tempClient.auth.signInWithPassword(
                  email: email,
                  password: oldPassword,
                );

                await tempClient.auth.signOut();

                await supabase.auth.updateUser(
                  UserAttributes(password: newPassword),
                );

                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                }
              } on AuthException catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      e.message.toLowerCase().contains('invalid login credentials')
                          ? 'Old password is incorrect'
                          : 'Failed to change password: ${e.message}',
                    ),
                  ),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to change password: $e'),
                  ),
                );
              } finally {
                if (dialogContext.mounted) {
                  setDialogState(() {
                    isSubmitting = false;
                  });
                }
              }
            }

            return WillPopScope(
              onWillPop: () async => !isSubmitting,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: const Text('Change Password'),
                content: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: oldPasswordController,
                          obscureText: obscureOld,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'Old Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscureOld
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () {
                                setDialogState(() {
                                  obscureOld = !obscureOld;
                                });
                              },
                            ),
                          ),
                          validator: (value) {
                            final text = (value ?? '').trim();
                            if (text.isEmpty) {
                              return 'Please enter old password';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: newPasswordController,
                          obscureText: obscureNew,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'New Password',
                            prefixIcon: const Icon(Icons.lock_reset_outlined),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscureNew
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () {
                                setDialogState(() {
                                  obscureNew = !obscureNew;
                                });
                              },
                            ),
                          ),
                          validator: (value) {
                            final text = (value ?? '').trim();
                            final oldText = oldPasswordController.text.trim();

                            if (text.isEmpty) {
                              return 'Please enter new password';
                            }
                            if (text.length < 6) {
                              return 'Password must be at least 6 characters';
                            }
                            if (text == oldText) {
                              return 'New password cannot be same as old password';
                            }

                            final hasUppercase = RegExp(r'[A-Z]').hasMatch(text);
                            final hasNumber = RegExp(r'[0-9]').hasMatch(text);
                            final hasSpecial =
                            RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(text);

                            if (!hasUppercase) {
                              return 'Must include at least 1 uppercase letter';
                            }
                            if (!hasNumber) {
                              return 'Must include at least 1 number';
                            }
                            if (!hasSpecial) {
                              return 'Must include at least 1 special character';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: confirmPasswordController,
                          obscureText: obscureConfirm,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => submitChangePassword(),
                          decoration: InputDecoration(
                            labelText: 'Confirm New Password',
                            prefixIcon:
                            const Icon(Icons.verified_user_outlined),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscureConfirm
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () {
                                setDialogState(() {
                                  obscureConfirm = !obscureConfirm;
                                });
                              },
                            ),
                          ),
                          validator: (value) {
                            final text = (value ?? '').trim();
                            final newText = newPasswordController.text.trim();

                            if (text.isEmpty) {
                              return 'Please confirm new password';
                            }
                            if (text != newText) {
                              return 'New passwords do not match';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: isSubmitting
                        ? null
                        : () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: isSubmitting ? null : submitChangePassword,
                    child: isSubmitting
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Text('Update'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldPasswordController.dispose();
      newPasswordController.dispose();
      confirmPasswordController.dispose();
    });

    if (passwordChanged == true) {
      if (!mounted) return;

      setState(() {
        isLoggingOutAfterPasswordChange = true;
      });

      try {
        await supabase.auth.signOut();

        if (!mounted) return;

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const LoginPage(
              successMessage:
              'Password changed successfully. Please login again with your new password.',
            ),
          ),
              (route) => false,
        );
      } catch (e) {
        if (!mounted) return;

        setState(() {
          isLoggingOutAfterPasswordChange = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to log out after password change: $e'),
          ),
        );
      }
    }
  }

  Future<void> deactivateAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('Deactivate Account'),
          content: const Text(
            'Are you sure you want to deactivate your account?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deactivate'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      setState(() {
        isLoading = true;
      });

      final user = supabase.auth.currentUser;
      if (user == null) return;

      await supabase.from('profiles').update({
        'status': 'inactive',
      }).eq('id', user.id);

      await supabase.auth.signOut();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginPage(),
        ),
            (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to deactivate account: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> logOut() async {
    await supabase.auth.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => const LoginPage(),
      ),
          (route) => false,
    );
  }

  Future<File?> cropProfileImage(String imagePath) async {
    try {
      final CroppedFile? croppedFile = await ImageCropper().cropImage(
        sourcePath: imagePath,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 85,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Profile Photo',
            toolbarColor: AppColors.primaryGreen,
            toolbarWidgetColor: Colors.white,
            backgroundColor: Colors.white,
            activeControlsWidgetColor: AppColors.primaryGreen,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
            hideBottomControls: false,
            cropStyle: CropStyle.circle,
          ),
          IOSUiSettings(
            title: 'Crop Profile Photo',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            cropStyle: CropStyle.circle,
          ),
        ],
      );

      if (croppedFile == null) return null;
      return File(croppedFile.path);
    } catch (e) {
      if (!mounted) return null;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Crop failed: $e')),
      );
      return null;
    }
  }

  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool enabled = true,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EEF3)),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        enabled: enabled,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1E293B),
        ),
        decoration: InputDecoration(
          border: InputBorder.none,
          icon: Icon(
            icon,
            color: AppColors.primaryGreen,
            size: 18,
          ),
          labelText: label,
          labelStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }

  Widget _buildSimpleTile({
    required IconData icon,
    required String title,
    required Color iconColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE8EEF3)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: Color(0xFFCBD5E1),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileAvatar() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 82,
          height: 82,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF083D34),
                Color(0xFF0F5B4C),
                Color(0xFF1C7A63),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF083D34).withOpacity(0.24),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF123C32),
              image: localProfileImageFile != null
                  ? DecorationImage(
                image: FileImage(localProfileImageFile!),
                fit: BoxFit.cover,
              )
                  : (profileImageUrl.isNotEmpty
                  ? DecorationImage(
                image: NetworkImage(profileImageUrl),
                fit: BoxFit.cover,
              )
                  : null),
            ),
            child: localProfileImageFile == null && profileImageUrl.isEmpty
                ? const Icon(
              Icons.person,
              size: 36,
              color: Color(0xFFD1FAE5),
            )
                : null,
          ),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: GestureDetector(
            onTap: isLoading ? null : uploadProfileImage,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: isLoading
                  ? const Padding(
                padding: EdgeInsets.all(6),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(
                Icons.camera_alt,
                color: Colors.white,
                size: 14,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCo2SummaryRow() {
    return Container(
      width: 300,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F8EE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.eco_outlined,
              color: Color(0xFF16A34A),
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total CO₂ Reduction',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            co2Reduction.toStringAsFixed(1),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeaderCard(String displayName) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F4F43),
            Color(0xFF166756),
            Color(0xFF2A7C68),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F4F43).withOpacity(0.20),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildProfileAvatar(),
          const SizedBox(height: 8),
          Text(
            displayName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            widget.email,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFFD6F5E8),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          _buildCo2SummaryRow(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = fullNameController.text.trim().isEmpty
        ? widget.fullName
        : fullNameController.text.trim();

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8F7),
      body: Stack(
        children: [
          isProfileLoading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(19),
                          ),
                          child: const Icon(
                            Icons.arrow_back_ios_new,
                            size: 17,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'My Profile',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                    children: [
                      _buildProfileHeaderCard(displayName),
                      const SizedBox(height: 14),
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 6),
                        child: Text(
                          'PERSONAL INFO',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF94A3B8),
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      _buildInputField(
                        label: 'Full Name',
                        controller: fullNameController,
                        icon: Icons.person_outline,
                      ),
                      _buildInputField(
                        label: 'Phone Number',
                        controller: phoneController,
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                      ),
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 6, top: 2),
                        child: Text(
                          'ACCOUNT',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF94A3B8),
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      _buildSimpleTile(
                        icon: Icons.lock_outline,
                        title: 'Change Password',
                        iconColor: Colors.blue,
                        onTap: isLoggingOutAfterPasswordChange ? null : changePassword,
                      ),
                      _buildSimpleTile(
                        icon: Icons.person_off_outlined,
                        title: 'Deactivate Account',
                        iconColor: Colors.redAccent,
                        onTap: isLoggingOutAfterPasswordChange ? null : deactivateAccount,
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: (isLoading || isLoggingOutAfterPasswordChange)
                              ? null
                              : saveProfile,
                          child: isLoading
                              ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.2,
                            ),
                          )
                              : const Text(
                            'Save Changes',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: isLoggingOutAfterPasswordChange ? null : logOut,
                        child: const Text(
                          'Log Out',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (isLoggingOutAfterPasswordChange)
            Container(
              color: Colors.black.withOpacity(0.20),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text(
                      'Logging out...',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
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
}