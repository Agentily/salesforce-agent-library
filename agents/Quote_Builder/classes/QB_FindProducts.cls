/**
 * Lists products and list prices. Read-only.
 */
public with sharing class QB_FindProducts {
  private static final Integer MAX_SHOWN = 20;

  public class Request {
    @InvocableVariable(
      label='Product'
      description='Part of a product name, a product code, or all'
      required=true
    )
    public String product;
    @InvocableVariable(
      label='Deal'
      description='Name or Id of a deal, to use its price book. May be blank'
    )
    public String deal;
  }

  /** Texts start blank: a null breaks the agent script when it joins texts. */
  public class Result {
    @InvocableVariable(label='Products' description='Products with list prices')
    public String products = '';
    @InvocableVariable(label='Is Success' description='Whether it worked')
    public Boolean isSuccess;
    @InvocableVariable(
      label='Error Message'
      description='Why it did not, in plain words'
    )
    public String errorMessage = '';
  }

  /**
   * List active products and list prices from the price book
   * @param requests One entry per request
   * @return One result per request, in the same order
   */
  @InvocableMethod(
    label='Find Products And Prices'
    description='List active products and list prices from the price book'
  )
  public static List<Result> execute(List<Request> requests) {
    List<Result> results = new List<Result>();
    for (Request request : requests) {
      Result result = new Result();
      result.isSuccess = false;
      try {
        Opportunity deal = QB_Deals.tidy(request.deal) == ''
          ? null
          : QB_Deals.find(request.deal);
        result.products = describe(
          new QB_Prices(deal).requireBook(),
          QB_Deals.tidy(request.product)
        );
        result.isSuccess = true;
        result.errorMessage = '';
      } catch (QB_Deals.QuoteException refusal) {
        result.errorMessage = refusal.getMessage();
      } catch (Exception e) {
        // Never surface internal errors in the conversation.
        System.debug(LoggingLevel.ERROR, 'QB_FindProducts: ' + e.getMessage());
        result.errorMessage = QB_Deals.TRY_LATER;
      }
      results.add(result);
    }
    return results;
  }

  private static String describe(QB_Prices prices, String wanted) {
    List<PricebookEntry> entries = prices.search(
      wanted == '' || wanted.equalsIgnoreCase('all')
        ? new List<String>()
        : new List<String>{ wanted }
    );
    if (entries.isEmpty()) {
      throw new QB_Deals.QuoteException(
        'No active product matching that was found in the price book ' +
          prices.book.Name +
          '.'
      );
    }
    List<String> lines = new List<String>{
      'Price book: ' +
      prices.book.Name +
      '. List prices, without tax:'
    };
    for (PricebookEntry entry : entries) {
      if (lines.size() <= MAX_SHOWN) {
        lines.add(
          '- ' +
            QB_Prices.productLabel(entry) +
            ': ' +
            prices.money(entry.UnitPrice)
        );
      }
    }
    if (entries.size() > MAX_SHOWN) {
      lines.add('There are more products. Ask for part of the name.');
    }
    return String.join(lines, '\n');
  }
}
