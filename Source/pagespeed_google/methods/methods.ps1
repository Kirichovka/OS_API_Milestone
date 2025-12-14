# Extracts and formats LCP (Largest Contentful Paint) distribution statistics
function Get-LcpStats
{
    param($data)

    $stats = @{}
    $dist = $data.loadingExperience.metrics.LARGEST_CONTENTFUL_PAINT_MS.distributions

    foreach ($item in $dist)
    {
        $max = $item | Select-Object -ExpandProperty max -ErrorAction SilentlyContinue
        $min = $item | Select-Object -ExpandProperty min -ErrorAction SilentlyContinue

        if ($null -ne $max) 
        {
             $label = "<" + ($max / 1000) + "s" 
        }
        elseif ($null -ne $min) 
        {
            $label = ">" + ($min / 1000) + "s"
        }
        else 
        { 
            continue 
        }

        $value = ($item.proportion * 100).ToString("0.00") + "%"
        $stats[$label] = $value
    }

    $stats
}


# Extracts and formats INP (Interaction to Next Paint) distribution statistics
function Get-InpStats 
{
    param($data)

    $stats = @{}
    $dist = $data.loadingExperience.metrics.INTERACTION_TO_NEXT_PAINT.distributions

    foreach ($item in $dist) 
    {
        $max = $item | Select-Object -ExpandProperty max -ErrorAction SilentlyContinue
        $min = $item | Select-Object -ExpandProperty min -ErrorAction SilentlyContinue

        if ($null -ne $max)
        {
            $label = "<" + $max + "ms"
        }
        elseif ($null -ne $min) 
        {
            $label = ">" + $min + "ms" 
        }
        else 
        {
            continue
        }

        $value = ($item.proportion * 100).ToString("0.00") + "%"
        $stats[$label] = $value
    }

    $stats
}


# Extracts and formats CLS (Cumulative Layout Shift) distribution statistics
function Get-ClsStats 
{
    param($data)

    $stats = @{}
    $dist = $data.loadingExperience.metrics.CUMULATIVE_LAYOUT_SHIFT_SCORE.distributions

    foreach ($item in $dist) 
    {
        $max = $item | Select-Object -ExpandProperty max -ErrorAction SilentlyContinue
        $min = $item | Select-Object -ExpandProperty min -ErrorAction SilentlyContinue

        if ($null -ne $max) 
        {
            $label = "<" + ($max / 100.0) 
        }
        elseif ($null -ne $min)
        {
            $label = ">" + ($min / 100.0)
        }
        else 
        {
            continue
        }

        $value = ($item.proportion * 100).ToString("0.00") + "%"
        $stats[$label] = $value
    }

    $stats
}
