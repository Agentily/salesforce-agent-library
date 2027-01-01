/**
 * Shows one open deal, with its products and quotes. Read-only.
 */
public with sharing class QB_GetDeal {
  public class Request {
    @InvocableVariable(
      label='Deal'
      description='Name, account name or Id of an open opportunity'
      required=true
    )
    public String deal;
  }

  /** Texts start blank: a null breaks the agent script when it joins texts. */
  public class Result {
    @InvocableVariable(label='Details' description='Facts about the deal')
    public String details = '';
    @InvocableVariable(label='Deal Id' description='Id of the opportunity')
    public String dealId = '';
    @InvocableVariable(
      label='Deal Label'
      description='Name and account of the opportunity'
    )
    public String dealLabel = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * Show one open deal with its products and quotes
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Get Deal For Quote'
    description='Show one open deal with its products and quotes'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = false;
      try {
        Opportunity deal = QB_Deals.find(request.deal);
        result.dealId = deal.Id;
        result.dealLabel = QB_Deals.label(deal);
        result.details = describe(deal);
        result.isSuccess = true;
        result.errorMessage = '';
      } catch (QB_Deals.QuoteException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (Exception e) {
        // Never surface internal errors in the conversation.
        System.debug(LoggingLevel.ERROR, 'QB_GetDeal: ' + e.getMessage());
        result.errorMessage = QB_Deals.TRY_LATER;
      }
      results.add(result);
    }
    return results;
  }

  private static String describe(Opportunity deal) {
    QB_Prices prices = new QB_Prices(deal);
    List<String> lines = new List<String>{
      'Deal: ' + QB_Deals.label(deal),
      'Stage: ' +
      deal.StageName +
      ', closes ' +
      QB_Prices.formatDate(deal.CloseDate),
      'Price book: ' +
      (prices.book == null ? 'not chosen' : prices.book.Name) +
      (prices.book?.IsActive == false ? ' (not active)' : ''),
      'Products on the deal:'
    };
    Integer before = lines.size();
    for (OpportunityLineItem item : [
      SELECT Quantity, UnitPrice, TotalPrice, Product2.Name
      FROM OpportunityLineItem
      WHERE OpportunityId = :deal.Id
      WITH USER_MODE
      ORDER BY SortOrder, Id
      LIMIT 50
    ]) {
      lines.add(
        '- ' +
          item.Quantity.stripTrailingZeros().toPlainString() +
          ' x ' +
          item.Product2.Name +
          ' at ' +
          prices.money(item.UnitPrice) +
          ' each, ' +
          prices.money(item.TotalPrice) +
          ' after any discount'
      );
    }
    if (lines.size() == before) {
      lines.add('- none');
    }
    lines.add('Newest quotes, at most 5:');
    before = lines.size();
    for (Quote other : [
      SELECT QuoteNumber, Name, Status, TotalPrice, ExpirationDate
      FROM Quote
      WHERE OpportunityId = :deal.Id
      WITH USER_MODE
      ORDER BY CreatedDate DESC, QuoteNumber DESC
      LIMIT 5
    ]) {
      lines.add(
        '- ' +
          other.QuoteNumber +
          ' "' +
          other.Name +
          '", status ' +
          (other.Status ?? 'not set') +
          ', total ' +
          prices.money(other.TotalPrice ?? 0) +
          (other.ExpirationDate == null
            ? ''
            : ', valid until ' + QB_Prices.formatDate(other.ExpirationDate))
      );
    }
    if (lines.size() == before) {
      lines.add('- none');
    }
    return String.join(lines, '\n');
  }
}
