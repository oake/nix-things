package com.charlesproxy.gui.menus;

import com.charlesproxy.CharlesContext;
import com.charlesproxy.wTti;
import com.charlesproxy.Strings_;
import com.charlesproxy.config.HNjT;
import com.charlesproxy.gui.CharlesFrame;
import com.charlesproxy.gui.tools.CharlesGUITool;
import com.charlesproxy.gui.tools.ToolCheckBoxMenuItem;
import com.charlesproxy.gui.tools.breakpoints.IBreakpointsTool;
import com.charlesproxy.HhHx.wzuW;
import com.charlesproxy.ssl.EmudhraMode;
import com.charlesproxy.tools.spi.lib.CharlesTool;
import java.awt.Toolkit;
import java.awt.event.ItemEvent;
import java.awt.event.ItemListener;
import java.lang.reflect.Constructor;
import javax.swing.AbstractButton;
import javax.swing.ButtonGroup;
import javax.swing.ButtonModel;
import javax.swing.JRadioButtonMenuItem;
import javax.swing.JCheckBoxMenuItem;
import javax.swing.JMenu;
import javax.swing.JMenuItem;
import javax.swing.KeyStroke;

public class ProxyMenu extends JMenu {
    private static Object make(String simpleName, Class<?>[] types, Object... args) {
        try {
            Class<?> cls = Class.forName("com.charlesproxy.gui.menus." + simpleName);
            Constructor<?> ctor = cls.getDeclaredConstructor(types);
            ctor.setAccessible(true);
            return ctor.newInstance(args);
        } catch (ReflectiveOperationException e) {
            throw new RuntimeException("Failed to construct " + simpleName, e);
        }
    }

    public ProxyMenu(String title, CharlesFrame charlesFrame) {
        super(title);
        CharlesContext context = CharlesContext.getInstance();

        JMenuItem startRecording = new JMenuItem(wzuW.NWbA(Strings_.Ccar));
        startRecording.setEnabled(false);
        startRecording.setMnemonic('r');
        startRecording.setAccelerator(
                KeyStroke.getKeyStroke(82, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx()));
        startRecording.addActionListener(
                (java.awt.event.ActionListener)
                        make("iRpT", new Class[] {ProxyMenu.class, CharlesFrame.class}, this, charlesFrame));
        charlesFrame.addPropertyChangeListener(
                (java.beans.PropertyChangeListener)
                        make("czXU", new Class[] {ProxyMenu.class, JMenuItem.class}, this, startRecording));
        CharlesContext.getInstance()
                .getProxyManager()
                .NWbA(
                        (java.beans.PropertyChangeListener)
                                make(
                                        "fAxE",
                                new Class[] {ProxyMenu.class, JMenuItem.class, CharlesFrame.class},
                                this,
                                        startRecording,
                                        charlesFrame));
        this.add(startRecording);

        HNjT sslConfiguration = context.getConfiguration().NWbA();
        JMenuItem sslProxying =
                new JMenuItem(
                        sslConfiguration.QYXS()
                                ? wzuW.NWbA(Strings_.aGco)
                                : wzuW.NWbA(Strings_.ROvs));
        sslProxying.setMnemonic('p');
        sslProxying.setAccelerator(
                KeyStroke.getKeyStroke(76, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx()));
        sslProxying.addActionListener(
                (java.awt.event.ActionListener)
                        make(
                                "kcEH",
                                new Class[] {ProxyMenu.class, HNjT.class, CharlesContext.class},
                                this,
                                sslConfiguration,
                                context));
        sslConfiguration.addPropertyChangeListener(
                "decryptSSL",
                (java.beans.PropertyChangeListener)
                        make("BLQs", new Class[] {ProxyMenu.class, JMenuItem.class}, this, sslProxying));
        this.add(sslProxying);

        JMenuItem throttling = new JMenuItem(wzuW.NWbA(Strings_.WiTG));
        throttling.setMnemonic('t');
        throttling.setAccelerator(
                KeyStroke.getKeyStroke(84, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx()));
        throttling.addActionListener(
                (java.awt.event.ActionListener)
                        make("uHhS", new Class[] {ProxyMenu.class, CharlesContext.class}, this, context));
        context.getProxyManager()
                .NWbA(
                        "throttling",
                        (java.beans.PropertyChangeListener)
                                make("FDKe", new Class[] {ProxyMenu.class, JMenuItem.class}, this, throttling));
        this.add(throttling);

        IBreakpointsTool breakpointsTool = context.getTool(IBreakpointsTool.class);
        boolean breakpointsActive = breakpointsTool.isActive();
        JMenuItem breakpoints =
                new JMenuItem(
                        breakpointsActive ? wzuW.NWbA(Strings_.Uefu) : wzuW.NWbA(Strings_.lLmm));
        breakpoints.setAccelerator(
                KeyStroke.getKeyStroke(75, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx()));
        breakpoints.addActionListener(
                (java.awt.event.ActionListener)
                        make(
                                "WCxa",
                                new Class[] {ProxyMenu.class, IBreakpointsTool.class},
                                this,
                                breakpointsTool));
        breakpointsTool.addToolListener(
                (com.charlesproxy.tools.spi.lib.ToolListener)
                        make("wkuN", new Class[] {ProxyMenu.class, JMenuItem.class}, this, breakpoints));
        this.add(breakpoints);

        this.addSeparator();
        this.add(charlesFrame.recordingSettingsAction);
        this.add(charlesFrame.sslSettingsAction)
                .setAccelerator(
                        KeyStroke.getKeyStroke(
                                76, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx() | 0x40));
        javax.swing.Action throttleSettingsAction =
                (javax.swing.Action)
                        make(
                                "ProxyMenu$8",
                                new Class[] {ProxyMenu.class, Strings_.class, CharlesFrame.class},
                                this,
                                Strings_.rvcE,
                                charlesFrame);
        this.add(throttleSettingsAction)
                .setAccelerator(
                        KeyStroke.getKeyStroke(
                                84, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx() | 0x40));

        for (CharlesTool charlesTool : context.getProxyTools()) {
            if (charlesTool == null) {
                this.addSeparator();
                continue;
            }
            if (charlesTool instanceof IBreakpointsTool) {
                JMenuItem toolItem = new JMenuItem(((IBreakpointsTool) charlesTool).getAction());
                toolItem.setAccelerator(((IBreakpointsTool) charlesTool).getAccelerator());
                this.add(toolItem);
                this.addSeparator();
                continue;
            }
            if (!(charlesTool instanceof CharlesGUITool)) continue;
            this.add(new ToolCheckBoxMenuItem((CharlesGUITool) charlesTool, true));
        }
        this.addSeparator();
        boolean addedPlatformToggle = false;
        if (wTti.NWbA()) {
            wTti macOSProxy = wTti.aXsk();
            if (macOSProxy != null) {
                JCheckBoxMenuItem macOSProxyItem = new JCheckBoxMenuItem(macOSProxy.uMFG());
                macOSProxyItem.setSelected(macOSProxy.niPW());
                macOSProxyItem.setMnemonic(macOSProxy.RwFZ());
                macOSProxyItem.setAccelerator(
                        KeyStroke.getKeyStroke(
                                80, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx() | 0x40));
                macOSProxyItem.addItemListener(
                        (ItemListener)
                                make("GIFr", new Class[] {ProxyMenu.class, wTti.class}, this, macOSProxy));
                macOSProxy.NWbA(
                        (java.beans.PropertyChangeListener)
                                make(
                                        "YBbp",
                                        new Class[] {ProxyMenu.class, JCheckBoxMenuItem.class},
                                        this,
                                        macOSProxyItem));
                this.add(macOSProxyItem);
            }
            addedPlatformToggle = true;
        }
        if (com.charlesproxy.Nvlo.wzuW.uMFG()) {
            JCheckBoxMenuItem windowsProxyItem = new JCheckBoxMenuItem(wzuW.NWbA(Strings_.QfkF));
            windowsProxyItem.setSelected(com.charlesproxy.Nvlo.wzuW.niPW());
            windowsProxyItem.setMnemonic('f');
            windowsProxyItem.setAccelerator(
                    KeyStroke.getKeyStroke(
                            70, Toolkit.getDefaultToolkit().getMenuShortcutKeyMaskEx() | 0x40));
            ItemListener windowsProxyListener =
                    (ItemListener) make("Mlmt", new Class[] {ProxyMenu.class}, this);
            windowsProxyItem.addItemListener(windowsProxyListener);
            com.charlesproxy.Nvlo.wzuW.NWbA(
                    (java.beans.PropertyChangeListener)
                            make(
                                    "XMON",
                                    new Class[] {ProxyMenu.class, JCheckBoxMenuItem.class, ItemListener.class},
                                    this,
                                    windowsProxyItem,
                                    windowsProxyListener));
            this.add(windowsProxyItem);
            addedPlatformToggle = true;
        }
        if (addedPlatformToggle) {
            this.addSeparator();
        }
        this.add(charlesFrame.proxySettingsAction);
        this.add(charlesFrame.dnsSettingsAction);
        this.add(charlesFrame.accessControlSettingsAction);
        JCheckBoxMenuItem externalProxyItem =
                new JCheckBoxMenuItem(charlesFrame.externalProxySettingsAction);
        externalProxyItem.setModel(
                (ButtonModel)
                        make(
                                "ProxyMenu$2",
                                new Class[] {ProxyMenu.class, CharlesContext.class},
                                this,
                                context));
        this.add(externalProxyItem);
        JCheckBoxMenuItem externalDnsItem =
                new JCheckBoxMenuItem(charlesFrame.externalDnsResolverSettingsAction);
        externalDnsItem.setModel(
                (ButtonModel)
                        make(
                                "ProxyMenu$3",
                                new Class[] {ProxyMenu.class, CharlesContext.class},
                                this,
                                context));
        this.add(externalDnsItem);
        JCheckBoxMenuItem remoteControlItem =
                new JCheckBoxMenuItem(charlesFrame.remoteControlSettingsAction);
        remoteControlItem.setModel(
                (ButtonModel)
                        make(
                                "ProxyMenu$1",
                                new Class[] {ProxyMenu.class, CharlesContext.class},
                                this,
                                context));
        this.add(remoteControlItem);

        // Signing CA selection (eMudhra Mode, like mitmproxy's --emudhra option).
        this.addSeparator();
        ButtonGroup caGroup = new ButtonGroup();
        JRadioButtonMenuItem charlesCAItem = new JRadioButtonMenuItem("Charles CA");
        JRadioButtonMenuItem comodoItem = new JRadioButtonMenuItem("eMudhra - Comodo AAA");
        JRadioButtonMenuItem emsignItem = new JRadioButtonMenuItem("eMudhra - emSign");
        caGroup.add(charlesCAItem);
        caGroup.add(comodoItem);
        caGroup.add(emsignItem);
        int preferredMode = EmudhraMode.getPreferredMode();
        charlesCAItem.setSelected(preferredMode == EmudhraMode.MODE_CHARLES);
        comodoItem.setSelected(preferredMode == EmudhraMode.MODE_COMODO);
        emsignItem.setSelected(preferredMode == EmudhraMode.MODE_EMSIGN);
        EmudhraMode.setMode(preferredMode);
        ItemListener caListener =
                new CaItemListener(charlesCAItem, comodoItem, emsignItem);
        charlesCAItem.addItemListener(caListener);
        comodoItem.addItemListener(caListener);
        emsignItem.addItemListener(caListener);
        this.add(charlesCAItem);
        this.add(comodoItem);
        this.add(emsignItem);
    }

    private static final class CaItemListener implements ItemListener {
        private final JMenuItem charlesCAItem;
        private final JMenuItem comodoItem;
        private final JMenuItem emsignItem;

        CaItemListener(JMenuItem charlesCAItem, JMenuItem comodoItem, JMenuItem emsignItem) {
            this.charlesCAItem = charlesCAItem;
            this.comodoItem = comodoItem;
            this.emsignItem = emsignItem;
        }

        @Override
        public void itemStateChanged(ItemEvent e) {
            if (e.getStateChange() != ItemEvent.SELECTED) {
                return;
            }
            Object source = e.getSource();
            if (source == comodoItem) {
                EmudhraMode.setMode(EmudhraMode.MODE_COMODO);
            } else if (source == emsignItem) {
                EmudhraMode.setMode(EmudhraMode.MODE_EMSIGN);
            } else {
                EmudhraMode.setMode(EmudhraMode.MODE_CHARLES);
            }
        }
    }

    public static void NWbA() {
        CharlesContext.getInstance()
                .error(
                        "One or more of the required proxy servers are not currently active. "
                                + "Please check the Proxy Settings.");
    }
}
