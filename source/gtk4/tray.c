/*
 * GTK4 StatusNotifierItem support for HwGUI.
 *
 * GTK4 removed GtkStatusIcon. This exports the StatusNotifierItem D-Bus
 * interface used by KDE Plasma and other freedesktop system trays.
 */

#include "hbapi.h"
#include "hbapiitm.h"
#include "hbvm.h"
#include "guilib.h"
#include <gtk/gtk.h>
#include <gio/gio.h>

static const char s_sniXml[] =
   "<node>"
   " <interface name='org.kde.StatusNotifierItem'>"
   "  <method name='Activate'><arg type='i' direction='in'/><arg type='i' direction='in'/></method>"
   "  <method name='SecondaryActivate'><arg type='i' direction='in'/><arg type='i' direction='in'/></method>"
   "  <method name='ContextMenu'><arg type='i' direction='in'/><arg type='i' direction='in'/></method>"
   "  <method name='Scroll'><arg type='i' direction='in'/><arg type='s' direction='in'/></method>"
   "  <property name='Category' type='s' access='read'/>"
   "  <property name='Id' type='s' access='read'/>"
   "  <property name='Title' type='s' access='read'/>"
   "  <property name='Status' type='s' access='read'/>"
   "  <property name='WindowId' type='u' access='read'/>"
   "  <property name='IconName' type='s' access='read'/>"
   "  <property name='IconPixmap' type='a(iiay)' access='read'/>"
   "  <property name='OverlayIconName' type='s' access='read'/>"
   "  <property name='OverlayIconPixmap' type='a(iiay)' access='read'/>"
   "  <property name='AttentionIconName' type='s' access='read'/>"
   "  <property name='AttentionIconPixmap' type='a(iiay)' access='read'/>"
   "  <property name='AttentionMovieName' type='s' access='read'/>"
   "  <property name='ToolTip' type='(sa(iiay)ss)' access='read'/>"
   "  <property name='ItemIsMenu' type='b' access='read'/>"
   "  <property name='Menu' type='o' access='read'/>"
   " </interface>"
   "</node>";

static GDBusConnection *s_bus;
static GDBusNodeInfo *s_node;
static GtkWidget *s_window;
static PHB_ITEM s_notify;
static guint s_objectId;
static char *s_iconName;
static char *s_title;
static char *s_tooltip;

static void sni_activate( void )
{
   if( s_notify && HB_IS_BLOCK( s_notify ) )
   {
      gboolean bWasVisible = s_window && gtk_widget_get_visible( s_window );
      hb_vmEvalBlock( s_notify );
      if( ! bWasVisible && s_window && gtk_widget_get_visible( s_window ) )
         gtk_window_present( GTK_WINDOW( s_window ) );
   }
   else if( s_window && GTK_IS_WINDOW( s_window ) )
   {
      gboolean bVisible = gtk_widget_get_visible( s_window );
      gtk_widget_set_visible( s_window, ! bVisible );
      if( ! bVisible )
         gtk_window_present( GTK_WINDOW( s_window ) );
   }
}

static void sni_method_call( GDBusConnection *connection, const gchar *sender,
                             const gchar *objectPath, const gchar *interfaceName,
                             const gchar *methodName, GVariant *parameters,
                             GDBusMethodInvocation *invocation, gpointer userData )
{
   HB_SYMBOL_UNUSED( connection );
   HB_SYMBOL_UNUSED( sender );
   HB_SYMBOL_UNUSED( objectPath );
   HB_SYMBOL_UNUSED( interfaceName );
   HB_SYMBOL_UNUSED( parameters );
   HB_SYMBOL_UNUSED( userData );

   if( g_str_equal( methodName, "Activate" ) ||
       g_str_equal( methodName, "SecondaryActivate" ) ||
       g_str_equal( methodName, "ContextMenu" ) )
      sni_activate();

   g_dbus_method_invocation_return_value( invocation, NULL );
}

static GVariant *sni_get_property( GDBusConnection *connection, const gchar *sender,
                                   const gchar *objectPath, const gchar *interfaceName,
                                   const gchar *propertyName, GError **error,
                                   gpointer userData )
{
   HB_SYMBOL_UNUSED( connection );
   HB_SYMBOL_UNUSED( sender );
   HB_SYMBOL_UNUSED( objectPath );
   HB_SYMBOL_UNUSED( interfaceName );
   HB_SYMBOL_UNUSED( error );
   HB_SYMBOL_UNUSED( userData );

   if( g_str_equal( propertyName, "Category" ) )
      return g_variant_new_string( "SystemServices" );
   if( g_str_equal( propertyName, "Id" ) )
      return g_variant_new_string( "letodb-monitor" );
   if( g_str_equal( propertyName, "Title" ) )
      return g_variant_new_string( s_title ? s_title : "LetoDBf Monitor" );
   if( g_str_equal( propertyName, "Status" ) )
      return g_variant_new_string( "Active" );
   if( g_str_equal( propertyName, "WindowId" ) )
      return g_variant_new_uint32( 0 );
   if( g_str_equal( propertyName, "IconName" ) )
      return g_variant_new_string( s_iconName ? s_iconName : "network-server" );
   if( g_str_equal( propertyName, "IconPixmap" ) ||
       g_str_equal( propertyName, "OverlayIconPixmap" ) ||
       g_str_equal( propertyName, "AttentionIconPixmap" ) )
      return g_variant_new_array( G_VARIANT_TYPE( "(iiay)" ), NULL, 0 );
   if( g_str_equal( propertyName, "OverlayIconName" ) ||
       g_str_equal( propertyName, "AttentionIconName" ) ||
       g_str_equal( propertyName, "AttentionMovieName" ) )
      return g_variant_new_string( "" );
   if( g_str_equal( propertyName, "ToolTip" ) )
      return g_variant_new( "(s@a(iiay)ss)",
                            s_iconName ? s_iconName : "network-server",
                            g_variant_new_array( G_VARIANT_TYPE( "(iiay)" ), NULL, 0 ),
                            s_title ? s_title : "LetoDBf Monitor",
                            s_tooltip ? s_tooltip : "LetoDBf Monitor" );
   if( g_str_equal( propertyName, "ItemIsMenu" ) )
      return g_variant_new_boolean( FALSE );
   if( g_str_equal( propertyName, "Menu" ) )
      return g_variant_new_object_path( "/NO_DBUSMENU" );

   return NULL;
}

static const GDBusInterfaceVTable s_vtable = {
   sni_method_call,
   sni_get_property,
   NULL,
   { 0 }
};

HB_FUNC( HWG_STATUSNOTIFIERINIT )
{
   GError *error = NULL;
   GVariant *reply;
   HB_BOOL bRegistered = HB_FALSE;
   PHB_ITEM block = hb_param( 5, HB_IT_BLOCK );

   if( s_bus && s_objectId )
      hb_retl( HB_TRUE );
   else if( ! GTK_IS_WINDOW( ( GtkWidget * ) HB_PARHANDLE( 1 ) ) )
      hb_retl( HB_FALSE );
   else
   {
      s_window = ( GtkWidget * ) HB_PARHANDLE( 1 );
      s_title = g_strdup( hb_parc( 2 ) && *hb_parc( 2 ) ? hb_parc( 2 ) : "HwGUI Application" );
      s_iconName = g_strdup( hb_parc( 3 ) && *hb_parc( 3 ) ? hb_parc( 3 ) : "network-server" );
      s_tooltip = g_strdup( hb_parc( 4 ) && *hb_parc( 4 ) ? hb_parc( 4 ) : s_title );
      if( block )
         s_notify = hb_itemNew( block );

      s_bus = g_bus_get_sync( G_BUS_TYPE_SESSION, NULL, &error );
      if( s_bus )
      {
         s_node = g_dbus_node_info_new_for_xml( s_sniXml, &error );
         if( s_node )
            s_objectId = g_dbus_connection_register_object(
               s_bus, "/StatusNotifierItem", s_node->interfaces[ 0 ],
               &s_vtable, NULL, NULL, &error );
      }

      if( s_objectId )
      {
         reply = g_dbus_connection_call_sync(
            s_bus, "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
            "org.kde.StatusNotifierWatcher", "RegisterStatusNotifierItem",
            g_variant_new( "(s)", "/StatusNotifierItem" ), NULL,
            G_DBUS_CALL_FLAGS_NONE, 2000, NULL, &error );
         if( reply )
         {
            g_variant_unref( reply );
            bRegistered = HB_TRUE;
         }
      }

      if( error )
      {
         g_warning( "HwGUI GTK4 tray registration failed: %s", error->message );
         g_error_free( error );
      }
      if( ! bRegistered && s_objectId )
      {
         g_dbus_connection_unregister_object( s_bus, s_objectId );
         s_objectId = 0;
      }
      if( ! bRegistered )
      {
         g_clear_pointer( &s_node, g_dbus_node_info_unref );
         g_clear_object( &s_bus );
         if( s_notify )
         {
            hb_itemRelease( s_notify );
            s_notify = NULL;
         }
         s_window = NULL;
         g_clear_pointer( &s_iconName, g_free );
         g_clear_pointer( &s_title, g_free );
         g_clear_pointer( &s_tooltip, g_free );
      }
      hb_retl( bRegistered );
   }
}

HB_FUNC( HWG_STATUSNOTIFIEREXIT )
{
   if( s_bus && s_objectId )
      g_dbus_connection_unregister_object( s_bus, s_objectId );
   s_objectId = 0;
   g_clear_pointer( &s_node, g_dbus_node_info_unref );
   g_clear_object( &s_bus );
   if( s_notify )
   {
      hb_itemRelease( s_notify );
      s_notify = NULL;
   }
   s_window = NULL;
   g_clear_pointer( &s_iconName, g_free );
   g_clear_pointer( &s_title, g_free );
   g_clear_pointer( &s_tooltip, g_free );
}
