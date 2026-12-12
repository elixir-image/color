defmodule Color.Validation do
  @moduledoc false

  # Checks a color struct supplied by a caller before it is converted,
  # so a malformed struct is an error rather than a crash part-way
  # through a conversion, and is an error on every path, including a
  # conversion to the space it is already in.
  #
  # Every channel must be a number no larger in magnitude than
  # `Color.Guards.max_channel/0`, `:alpha` must be `nil` or a number
  # in `[0, 1]`, and every parameter field (illuminant, observer angle,
  # working space, YCbCr variant, ICtCp transfer) must be valid. A hue
  # outside its range is wrapped into it; every other value is
  # returned unchanged.

  import Color.Guards, only: [is_channel: 1]

  alias Color.Tristimulus

  @parameter_fields [:alpha, :illuminant, :observer_angle, :working_space, :variant, :transfer]
  @degree_hue_spaces [Color.Oklch, Color.LCHab, Color.LCHuv, Color.HSLuv, Color.HPLuv]
  @unit_hue_spaces [Color.HSL, Color.HSV]
  @ycbcr_variants [:bt601, :bt709, :bt2020]
  @ictcp_transfers [:pq, :hlg]

  @doc false
  # The error a space's `to_xyz` returns for a value its guards
  # reject: the struct check's own error for a struct of that space,
  # otherwise an `InvalidColorError`.
  @spec invalid(term(), module()) :: {:error, Exception.t()}
  def invalid(%module{} = color, module) do
    case validate_struct(color) do
      {:error, _exception} = error ->
        error

      {:ok, _color} ->
        {:error, %Color.InvalidColorError{value: color, reason: "not a valid #{inspect(module)}"}}
    end
  end

  def invalid(value, module) do
    {:error,
     %Color.InvalidColorError{value: value, reason: "expected a #{inspect(module)} struct"}}
  end

  # Checks the reference white of a struct that carries one, for the
  # spaces whose `to_xyz` does not look it up itself.
  @spec validate_parameters(struct()) :: :ok | {:error, Exception.t()}
  def validate_parameters(color) do
    check_parameters(color)
  end

  # The error a `from_xyz` function returns for a value that is not a
  # `Color.XYZ`.
  @spec not_xyz(term()) :: {:error, Exception.t()}
  def not_xyz(value) do
    {:error, %Color.InvalidColorError{value: value, reason: "expected a Color.XYZ struct"}}
  end

  @spec validate_struct(struct()) :: {:ok, struct()} | {:error, Exception.t()}
  def validate_struct(%_{} = color) do
    with :ok <- check_channels(color),
         :ok <- check_alpha(color),
         :ok <- check_parameters(color) do
      {:ok, normalise_hue(color)}
    end
  end

  defp check_channels(color) do
    check_fields(:maps.to_list(color), color)
  end

  defp check_fields([], _color) do
    :ok
  end

  defp check_fields([{_field, value} | rest], color) when is_channel(value) do
    check_fields(rest, color)
  end

  defp check_fields([{field, _value} | rest], color)
       when field == :__struct__ or field in @parameter_fields do
    check_fields(rest, color)
  end

  defp check_fields([{field, value} | _rest], %struct{} = color) when is_number(value) do
    {:error,
     %Color.InvalidColorError{
       value: color,
       space: inspect(struct),
       reason:
         "channel #{inspect(field)} is #{inspect(value)}, " <>
           "larger in magnitude than #{Color.Guards.max_channel()}"
     }}
  end

  defp check_fields([{field, value} | _rest], %struct{} = color) do
    {:error,
     %Color.InvalidColorError{
       value: color,
       space: inspect(struct),
       reason: "channel #{inspect(field)} is #{inspect(value)}, not a number"
     }}
  end

  defp check_alpha(%{alpha: nil}) do
    :ok
  end

  defp check_alpha(%{alpha: alpha}) when is_number(alpha) and alpha >= 0 and alpha <= 1 do
    :ok
  end

  defp check_alpha(%struct{alpha: alpha}) do
    {:error,
     %Color.InvalidComponentError{
       space: "#{inspect(struct)} alpha",
       value: alpha,
       range: {0.0, 1.0},
       reason: :out_of_range
     }}
  end

  # An XYZ value may leave its reference white unspecified, in which
  # case it is not chromatically adapted.
  defp check_parameters(%Color.XYZ{illuminant: nil, observer_angle: nil}) do
    :ok
  end

  defp check_parameters(%{illuminant: illuminant, observer_angle: observer_angle}) do
    with {:ok, _illuminant} <- Tristimulus.validate_illuminant(illuminant),
         {:ok, _observer_angle} <- Tristimulus.validate_observer_angle(observer_angle) do
      :ok
    end
  end

  defp check_parameters(%Color.RGB{working_space: working_space}) do
    with {:ok, _matrices} <- Color.RGB.WorkingSpace.rgb_conversion_matrix(working_space) do
      :ok
    end
  end

  defp check_parameters(%Color.YCbCr{variant: variant}) do
    check_member(:variant, variant, @ycbcr_variants)
  end

  defp check_parameters(%Color.ICtCp{transfer: transfer}) do
    check_member(:transfer, transfer, @ictcp_transfers)
  end

  defp check_parameters(_color) do
    :ok
  end

  defp check_member(argument, value, valid) do
    if value in valid do
      :ok
    else
      {:error, %Color.InvalidArgumentError{argument: argument, value: value, valid: valid}}
    end
  end

  defp normalise_hue(%struct{h: h} = color) when struct in @degree_hue_spaces do
    %{color | h: wrap_hue(h, 360)}
  end

  defp normalise_hue(%struct{h: h} = color) when struct in @unit_hue_spaces do
    %{color | h: wrap_hue(h, 1)}
  end

  defp normalise_hue(color) do
    color
  end

  # A hue already in `[0, full_turn)` is returned as it is, integer or
  # float; only one outside it is wrapped. One a rounding error below
  # zero wraps to `full_turn` itself.
  @doc false
  @spec wrap_hue(number(), pos_integer()) :: number()
  def wrap_hue(hue, full_turn) when hue >= 0 and hue < full_turn do
    hue
  end

  def wrap_hue(hue, full_turn) do
    remainder = :math.fmod(hue, full_turn)

    if remainder < 0 do
      remainder + full_turn
    else
      remainder
    end
  end
end
