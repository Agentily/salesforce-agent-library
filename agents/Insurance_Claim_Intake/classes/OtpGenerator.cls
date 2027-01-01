/**
 * Invocable action that generates a cryptographically random 6-digit one-time password.
 *
 * Used by the Contact Verification Agent flows to issue time-limited codes for
 * identity verification before sharing any customer account information.
 *
 * Flow action label : Generate 6-Digit OTP
 * Category          : Contact Verification
 * Target flows      : Send_Verification_OTP
 */
public with sharing class OtpGenerator {
  /**
   * Input wrapper for the invocable method.
   * The dummy field satisfies Apex's requirement that InvocableMethod
   * receives a typed List even when no real input is needed.
   */
  public with sharing class OtpRequest {
    @InvocableVariable(
      label='Dummy Input'
      description='Unused — required to satisfy InvocableMethod contract'
    )
    public String dummy;
  }

  /**
   * Output wrapper. otpCode is mapped to a Flow String variable via
   * <outputParameters><name>otpCode</name></outputParameters> in calling flows.
   */
  public with sharing class OtpResult {
    @InvocableVariable(
      label='OTP Code'
      description='6-digit one-time password in the range 100000–999999'
    )
    public String otpCode;
  }

  /**
   * Generates a single 6-digit OTP per invocation.
   *
   * Uses Crypto.getRandomInteger(), a cryptographically secure source, mapped
   * to 100000-999999 so the code is always 6 digits without zero-padding.
   *
   * @param  requests  List of OtpRequest instances (one per record in the flow)
   * @return           List of OtpResult, each containing a 6-digit code string
   */
  @InvocableMethod(
    label='Generate 6-Digit OTP'
    description='Returns a 6-digit one-time password for Contact identity verification'
    category='Contact Verification'
  )
  public static List<OtpResult> generate(List<OtpRequest> requests) {
    List<OtpResult> results = new List<OtpResult>();
    for (Integer i = 0; i < requests.size(); i++) {
      OtpResult result = new OtpResult();
      Long positive = Math.abs((Long) Crypto.getRandomInteger());
      result.otpCode = String.valueOf(100000 + Math.mod(positive, 900000L));
      results.add(result);
    }
    return results;
  }
}
