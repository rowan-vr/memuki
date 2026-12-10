// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/accounts.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use deviceKindDescriptor instead')
const DeviceKind$json = {
  '1': 'DeviceKind',
  '2': [
    {'1': 'DEVICE_KIND_UNSPECIFIED', '2': 0},
    {'1': 'DEVICE_KIND_APP', '2': 1},
    {'1': 'DEVICE_KIND_WEB', '2': 2},
  ],
};

/// Descriptor for `DeviceKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List deviceKindDescriptor = $convert.base64Decode(
    'CgpEZXZpY2VLaW5kEhsKF0RFVklDRV9LSU5EX1VOU1BFQ0lGSUVEEAASEwoPREVWSUNFX0tJTk'
    'RfQVBQEAESEwoPREVWSUNFX0tJTkRfV0VCEAI=');

@$core.Deprecated('Use sessionDescriptor instead')
const Session$json = {
  '1': 'Session',
  '2': [
    {'1': 'account_id', '3': 1, '4': 1, '5': 9, '10': 'accountId'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'access_token', '3': 3, '4': 1, '5': 9, '10': 'accessToken'},
    {
      '1': 'access_expires_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'accessExpiresAt'
    },
    {'1': 'refresh_token', '3': 5, '4': 1, '5': 9, '10': 'refreshToken'},
  ],
};

/// Descriptor for `Session`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sessionDescriptor = $convert.base64Decode(
    'CgdTZXNzaW9uEh0KCmFjY291bnRfaWQYASABKAlSCWFjY291bnRJZBIbCglkZXZpY2VfaWQYAi'
    'ABKAlSCGRldmljZUlkEiEKDGFjY2Vzc190b2tlbhgDIAEoCVILYWNjZXNzVG9rZW4SRgoRYWNj'
    'ZXNzX2V4cGlyZXNfYXQYBCABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUg9hY2Nlc3'
    'NFeHBpcmVzQXQSIwoNcmVmcmVzaF90b2tlbhgFIAEoCVIMcmVmcmVzaFRva2Vu');

@$core.Deprecated('Use devSignInRequestDescriptor instead')
const DevSignInRequest$json = {
  '1': 'DevSignInRequest',
  '2': [
    {'1': 'device_name', '3': 1, '4': 1, '5': 12, '10': 'deviceName'},
  ],
};

/// Descriptor for `DevSignInRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List devSignInRequestDescriptor = $convert.base64Decode(
    'ChBEZXZTaWduSW5SZXF1ZXN0Eh8KC2RldmljZV9uYW1lGAEgASgMUgpkZXZpY2VOYW1l');

@$core.Deprecated('Use refreshRequestDescriptor instead')
const RefreshRequest$json = {
  '1': 'RefreshRequest',
  '2': [
    {'1': 'refresh_token', '3': 1, '4': 1, '5': 9, '10': 'refreshToken'},
  ],
};

/// Descriptor for `RefreshRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List refreshRequestDescriptor = $convert.base64Decode(
    'Cg5SZWZyZXNoUmVxdWVzdBIjCg1yZWZyZXNoX3Rva2VuGAEgASgJUgxyZWZyZXNoVG9rZW4=');

@$core.Deprecated('Use deviceDescriptor instead')
const Device$json = {
  '1': 'Device',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.memuki.sync.v1.DeviceKind',
      '10': 'kind'
    },
    {'1': 'name', '3': 3, '4': 1, '5': 12, '10': 'name'},
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'last_seen_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastSeenAt'
    },
    {'1': 'current', '3': 6, '4': 1, '5': 8, '10': 'current'},
  ],
};

/// Descriptor for `Device`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deviceDescriptor = $convert.base64Decode(
    'CgZEZXZpY2USDgoCaWQYASABKAlSAmlkEi4KBGtpbmQYAiABKA4yGi5tZW11a2kuc3luYy52MS'
    '5EZXZpY2VLaW5kUgRraW5kEhIKBG5hbWUYAyABKAxSBG5hbWUSOQoKY3JlYXRlZF9hdBgEIAEo'
    'CzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCWNyZWF0ZWRBdBI8CgxsYXN0X3NlZW5fYX'
    'QYBSABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgpsYXN0U2VlbkF0EhgKB2N1cnJl'
    'bnQYBiABKAhSB2N1cnJlbnQ=');

@$core.Deprecated('Use deviceListDescriptor instead')
const DeviceList$json = {
  '1': 'DeviceList',
  '2': [
    {
      '1': 'devices',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.Device',
      '10': 'devices'
    },
  ],
};

/// Descriptor for `DeviceList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deviceListDescriptor = $convert.base64Decode(
    'CgpEZXZpY2VMaXN0EjAKB2RldmljZXMYASADKAsyFi5tZW11a2kuc3luYy52MS5EZXZpY2VSB2'
    'RldmljZXM=');

@$core.Deprecated('Use authMethodsDescriptor instead')
const AuthMethods$json = {
  '1': 'AuthMethods',
  '2': [
    {
      '1': 'providers',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.AuthProvider',
      '10': 'providers'
    },
    {'1': 'passkeys', '3': 2, '4': 1, '5': 8, '10': 'passkeys'},
    {'1': 'native_passkeys', '3': 3, '4': 1, '5': 8, '10': 'nativePasskeys'},
    {'1': 'passkey_rp_id', '3': 4, '4': 1, '5': 9, '10': 'passkeyRpId'},
  ],
};

/// Descriptor for `AuthMethods`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List authMethodsDescriptor = $convert.base64Decode(
    'CgtBdXRoTWV0aG9kcxI6Cglwcm92aWRlcnMYASADKAsyHC5tZW11a2kuc3luYy52MS5BdXRoUH'
    'JvdmlkZXJSCXByb3ZpZGVycxIaCghwYXNza2V5cxgCIAEoCFIIcGFzc2tleXMSJwoPbmF0aXZl'
    'X3Bhc3NrZXlzGAMgASgIUg5uYXRpdmVQYXNza2V5cxIiCg1wYXNza2V5X3JwX2lkGAQgASgJUg'
    'twYXNza2V5UnBJZA==');

@$core.Deprecated('Use authProviderDescriptor instead')
const AuthProvider$json = {
  '1': 'AuthProvider',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'issuer', '3': 3, '4': 1, '5': 9, '10': 'issuer'},
    {'1': 'client_id', '3': 4, '4': 1, '5': 9, '10': 'clientId'},
    {'1': 'client_secret', '3': 5, '4': 1, '5': 9, '10': 'clientSecret'},
    {'1': 'native', '3': 6, '4': 1, '5': 8, '10': 'native'},
    {'1': 'ios_client_id', '3': 7, '4': 1, '5': 9, '10': 'iosClientId'},
    {'1': 'android_client_id', '3': 8, '4': 1, '5': 9, '10': 'androidClientId'},
    {'1': 'ios_native', '3': 9, '4': 1, '5': 8, '10': 'iosNative'},
  ],
};

/// Descriptor for `AuthProvider`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List authProviderDescriptor = $convert.base64Decode(
    'CgxBdXRoUHJvdmlkZXISDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSFgoGaX'
    'NzdWVyGAMgASgJUgZpc3N1ZXISGwoJY2xpZW50X2lkGAQgASgJUghjbGllbnRJZBIjCg1jbGll'
    'bnRfc2VjcmV0GAUgASgJUgxjbGllbnRTZWNyZXQSFgoGbmF0aXZlGAYgASgIUgZuYXRpdmUSIg'
    'oNaW9zX2NsaWVudF9pZBgHIAEoCVILaW9zQ2xpZW50SWQSKgoRYW5kcm9pZF9jbGllbnRfaWQY'
    'CCABKAlSD2FuZHJvaWRDbGllbnRJZBIdCgppb3NfbmF0aXZlGAkgASgIUglpb3NOYXRpdmU=');

@$core.Deprecated('Use oidcNonceDescriptor instead')
const OidcNonce$json = {
  '1': 'OidcNonce',
  '2': [
    {'1': 'nonce', '3': 1, '4': 1, '5': 9, '10': 'nonce'},
  ],
};

/// Descriptor for `OidcNonce`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List oidcNonceDescriptor =
    $convert.base64Decode('CglPaWRjTm9uY2USFAoFbm9uY2UYASABKAlSBW5vbmNl');

@$core.Deprecated('Use oidcSignInRequestDescriptor instead')
const OidcSignInRequest$json = {
  '1': 'OidcSignInRequest',
  '2': [
    {'1': 'provider', '3': 1, '4': 1, '5': 9, '10': 'provider'},
    {'1': 'id_token', '3': 2, '4': 1, '5': 9, '10': 'idToken'},
    {'1': 'device_name', '3': 3, '4': 1, '5': 12, '10': 'deviceName'},
  ],
};

/// Descriptor for `OidcSignInRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List oidcSignInRequestDescriptor = $convert.base64Decode(
    'ChFPaWRjU2lnbkluUmVxdWVzdBIaCghwcm92aWRlchgBIAEoCVIIcHJvdmlkZXISGQoIaWRfdG'
    '9rZW4YAiABKAlSB2lkVG9rZW4SHwoLZGV2aWNlX25hbWUYAyABKAxSCmRldmljZU5hbWU=');

@$core.Deprecated('Use codeSignInRequestDescriptor instead')
const CodeSignInRequest$json = {
  '1': 'CodeSignInRequest',
  '2': [
    {'1': 'code', '3': 1, '4': 1, '5': 9, '10': 'code'},
    {'1': 'code_verifier', '3': 2, '4': 1, '5': 9, '10': 'codeVerifier'},
    {'1': 'device_name', '3': 3, '4': 1, '5': 12, '10': 'deviceName'},
  ],
};

/// Descriptor for `CodeSignInRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List codeSignInRequestDescriptor = $convert.base64Decode(
    'ChFDb2RlU2lnbkluUmVxdWVzdBISCgRjb2RlGAEgASgJUgRjb2RlEiMKDWNvZGVfdmVyaWZpZX'
    'IYAiABKAlSDGNvZGVWZXJpZmllchIfCgtkZXZpY2VfbmFtZRgDIAEoDFIKZGV2aWNlTmFtZQ==');

@$core.Deprecated('Use accountInfoDescriptor instead')
const AccountInfo$json = {
  '1': 'AccountInfo',
  '2': [
    {
      '1': 'methods',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.SignInMethod',
      '10': 'methods'
    },
    {'1': 'storage_used', '3': 2, '4': 1, '5': 4, '10': 'storageUsed'},
    {'1': 'storage_quota', '3': 3, '4': 1, '5': 4, '10': 'storageQuota'},
    {
      '1': 'verified_until',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'verifiedUntil'
    },
  ],
};

/// Descriptor for `AccountInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List accountInfoDescriptor = $convert.base64Decode(
    'CgtBY2NvdW50SW5mbxI2CgdtZXRob2RzGAEgAygLMhwubWVtdWtpLnN5bmMudjEuU2lnbkluTW'
    'V0aG9kUgdtZXRob2RzEiEKDHN0b3JhZ2VfdXNlZBgCIAEoBFILc3RvcmFnZVVzZWQSIwoNc3Rv'
    'cmFnZV9xdW90YRgDIAEoBFIMc3RvcmFnZVF1b3RhEkEKDnZlcmlmaWVkX3VudGlsGAQgASgLMh'
    'ouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFINdmVyaWZpZWRVbnRpbA==');

@$core.Deprecated('Use signInMethodDescriptor instead')
const SignInMethod$json = {
  '1': 'SignInMethod',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'passkey', '3': 3, '4': 1, '5': 8, '10': 'passkey'},
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'last_used_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastUsedAt'
    },
  ],
};

/// Descriptor for `SignInMethod`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List signInMethodDescriptor = $convert.base64Decode(
    'CgxTaWduSW5NZXRob2QSDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGAoHcG'
    'Fzc2tleRgDIAEoCFIHcGFzc2tleRI5CgpjcmVhdGVkX2F0GAQgASgLMhouZ29vZ2xlLnByb3Rv'
    'YnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0EjwKDGxhc3RfdXNlZF9hdBgFIAEoCzIaLmdvb2dsZS'
    '5wcm90b2J1Zi5UaW1lc3RhbXBSCmxhc3RVc2VkQXQ=');

@$core.Deprecated('Use providerProofDescriptor instead')
const ProviderProof$json = {
  '1': 'ProviderProof',
  '2': [
    {'1': 'provider', '3': 1, '4': 1, '5': 9, '10': 'provider'},
    {'1': 'id_token', '3': 2, '4': 1, '5': 9, '10': 'idToken'},
    {'1': 'code', '3': 3, '4': 1, '5': 9, '10': 'code'},
    {'1': 'code_verifier', '3': 4, '4': 1, '5': 9, '10': 'codeVerifier'},
  ],
};

/// Descriptor for `ProviderProof`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List providerProofDescriptor = $convert.base64Decode(
    'Cg1Qcm92aWRlclByb29mEhoKCHByb3ZpZGVyGAEgASgJUghwcm92aWRlchIZCghpZF90b2tlbh'
    'gCIAEoCVIHaWRUb2tlbhISCgRjb2RlGAMgASgJUgRjb2RlEiMKDWNvZGVfdmVyaWZpZXIYBCAB'
    'KAlSDGNvZGVWZXJpZmllcg==');

@$core.Deprecated('Use passkeyTicketRequestDescriptor instead')
const PasskeyTicketRequest$json = {
  '1': 'PasskeyTicketRequest',
  '2': [
    {'1': 'mode', '3': 1, '4': 1, '5': 9, '10': 'mode'},
  ],
};

/// Descriptor for `PasskeyTicketRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List passkeyTicketRequestDescriptor = $convert
    .base64Decode('ChRQYXNza2V5VGlja2V0UmVxdWVzdBISCgRtb2RlGAEgASgJUgRtb2Rl');

@$core.Deprecated('Use passkeyTicketDescriptor instead')
const PasskeyTicket$json = {
  '1': 'PasskeyTicket',
  '2': [
    {'1': 'ticket', '3': 1, '4': 1, '5': 9, '10': 'ticket'},
  ],
};

/// Descriptor for `PasskeyTicket`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List passkeyTicketDescriptor = $convert
    .base64Decode('Cg1QYXNza2V5VGlja2V0EhYKBnRpY2tldBgBIAEoCVIGdGlja2V0');

@$core.Deprecated('Use passkeyBeginRequestDescriptor instead')
const PasskeyBeginRequest$json = {
  '1': 'PasskeyBeginRequest',
  '2': [
    {'1': 'mode', '3': 1, '4': 1, '5': 9, '10': 'mode'},
    {'1': 'ticket', '3': 2, '4': 1, '5': 9, '10': 'ticket'},
    {'1': 'code_challenge', '3': 3, '4': 1, '5': 9, '10': 'codeChallenge'},
  ],
};

/// Descriptor for `PasskeyBeginRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List passkeyBeginRequestDescriptor = $convert.base64Decode(
    'ChNQYXNza2V5QmVnaW5SZXF1ZXN0EhIKBG1vZGUYASABKAlSBG1vZGUSFgoGdGlja2V0GAIgAS'
    'gJUgZ0aWNrZXQSJQoOY29kZV9jaGFsbGVuZ2UYAyABKAlSDWNvZGVDaGFsbGVuZ2U=');

@$core.Deprecated('Use passkeyBeginDescriptor instead')
const PasskeyBegin$json = {
  '1': 'PasskeyBegin',
  '2': [
    {'1': 'ceremony', '3': 1, '4': 1, '5': 9, '10': 'ceremony'},
    {'1': 'options_json', '3': 2, '4': 1, '5': 9, '10': 'optionsJson'},
  ],
};

/// Descriptor for `PasskeyBegin`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List passkeyBeginDescriptor = $convert.base64Decode(
    'CgxQYXNza2V5QmVnaW4SGgoIY2VyZW1vbnkYASABKAlSCGNlcmVtb255EiEKDG9wdGlvbnNfan'
    'NvbhgCIAEoCVILb3B0aW9uc0pzb24=');

@$core.Deprecated('Use passkeyCodeDescriptor instead')
const PasskeyCode$json = {
  '1': 'PasskeyCode',
  '2': [
    {'1': 'code', '3': 1, '4': 1, '5': 9, '10': 'code'},
  ],
};

/// Descriptor for `PasskeyCode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List passkeyCodeDescriptor =
    $convert.base64Decode('CgtQYXNza2V5Q29kZRISCgRjb2RlGAEgASgJUgRjb2Rl');
