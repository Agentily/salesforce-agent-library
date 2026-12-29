/**
 * Unit tests for OtpGenerator.
 *
 * Covers: output format (6-digit numeric string), value range, and
 * statistical uniqueness across multiple invocations.
 */
@IsTest
private with sharing class OtpGeneratorTest {
  @IsTest
  static void generateReturnsSixDigitCode() {
    OtpGenerator.OtpRequest req = new OtpGenerator.OtpRequest();
    req.dummy = '';

    Test.startTest();
    List<OtpGenerator.OtpResult> results = OtpGenerator.generate(
      new List<OtpGenerator.OtpRequest>{ req }
    );
    Test.stopTest();

    Assert.areEqual(
      1,
      results.size(),
      'Should return exactly one result per input'
    );

    String code = results[0].otpCode;
    Assert.areEqual(6, code.length(), 'OTP must be exactly 6 characters');
    Assert.isTrue(code.isNumeric(), 'OTP must contain only numeric characters');

    Integer codeInt = Integer.valueOf(code);
    Assert.isTrue(
      codeInt >= 100000 && codeInt <= 999999,
      'OTP must be in the range 100000–999999'
    );
  }

  @IsTest
  static void generateReturnsDifferentCodesAcrossInvocations() {
    Set<String> codes = new Set<String>();

    Test.startTest();
    for (Integer i = 0; i < 10; i++) {
      OtpGenerator.OtpRequest req = new OtpGenerator.OtpRequest();
      List<OtpGenerator.OtpResult> results = OtpGenerator.generate(
        new List<OtpGenerator.OtpRequest>{ req }
      );
      codes.add(results[0].otpCode);
    }
    Test.stopTest();

    Assert.isTrue(
      codes.size() > 1,
      'Multiple invocations should produce different OTPs'
    );
  }
}
