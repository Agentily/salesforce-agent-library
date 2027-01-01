/**
 * Agent action: returns the sample weather for each requested date.
 */
public with sharing class CheckWeather {
  /**
   * @param requests One entry per date to check
   * @return One response per request, in the same order
   */
  @InvocableMethod(
    label='Check Weather'
    description='Check weather at Example Resort at a specific date'
  )
  public static List<WeatherResponse> getWeather(
    List<WeatherRequest> requests
  ) {
    List<WeatherResponse> responses = new List<WeatherResponse>();
    for (WeatherRequest request : requests) {
      responses.add(
        toResponse(
          WeatherService.getResortWeather((Datetime) request.dateToCheck)
        )
      );
    }
    return responses;
  }

  private static WeatherResponse toResponse(WeatherService.Weather weather) {
    WeatherResponse response = new WeatherResponse();
    response.minTemperature = weather.minTemperatureC;
    response.maxTemperature = weather.maxTemperatureC;
    response.temperatureDescription =
      'Temperatures will be between ' +
      weather.minTemperatureC +
      '°C (' +
      weather.minTemperatureF +
      '°F) and ' +
      weather.maxTemperatureC +
      '°C (' +
      weather.maxTemperatureF +
      '°F) at Example Resort.';
    return response;
  }

  public class WeatherRequest {
    @InvocableVariable(
      label='Date To Check'
      required=true
      description='Date for which we want to check the temperature. The variable needs to be an Apex Date type with format yyyy-MM-dd.'
    )
    public Date dateToCheck;
  }

  public class WeatherResponse {
    @InvocableVariable(
      label='Minimum Temperature'
      description='Minimum temperature in Celsius at Example Resort location for the provided date'
    )
    public Decimal minTemperature;
    @InvocableVariable(
      label='Maximum Temperature'
      description='Maximum temperature in Celsius at Example Resort location for the provided date'
    )
    public Decimal maxTemperature;
    @InvocableVariable(
      label='Temperature Description'
      description='Description of temperatures at Example Resort location for the provided date'
    )
    public String temperatureDescription;
  }
}
